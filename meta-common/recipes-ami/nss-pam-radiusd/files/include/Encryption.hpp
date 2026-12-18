#include <fcntl.h>
#include <openssl/bio.h>
#include <openssl/buffer.h>
#include <openssl/conf.h>
#include <openssl/err.h>
#include <openssl/evp.h>
#include <openssl/rand.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <unistd.h>

#include <cerrno>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <iostream>
#include <string>
#include <vector>

// Shared AES key/IV location used by every package (EST + RADIUS) so a single
// key encrypts all secrets at rest. First writer wins; the rest only read it.
const char* aesKeyDir = "/etc/credstore.encrypted";
const char* aesKeyFile = "/etc/credstore.encrypted/AESKey";
const char* aesIVFile = "/etc/credstore.encrypted/AESIV";
// Serializes key/IV generation across all packages (EST + RADIUS).
const char* aesKeyLockFile = "/etc/credstore.encrypted/.AESKey.lock";

#define AES_MAX_KEY_LENGTH 32 // 256 bits
#define AES_MAX_IV_LENGTH 16  // 128 bits

char* base64_encode(const unsigned char* input, int length)
{
    BIO *bio, *b64;
    BUF_MEM* bufferPtr;

    b64 = BIO_new(BIO_f_base64());
    bio = BIO_new(BIO_s_mem());
    bio = BIO_push(b64, bio);

    BIO_set_flags(bio, BIO_FLAGS_BASE64_NO_NL);
    BIO_write(bio, input, length);
    BIO_flush(bio);
    BIO_get_mem_ptr(bio, &bufferPtr);

    char* output = (char*)malloc(bufferPtr->length + 1);
    memcpy(output, bufferPtr->data, bufferPtr->length);
    output[bufferPtr->length] = '\0';

    BIO_free_all(bio);
    return output;
}

unsigned char* base64_decode(const char* input, int* out_length)
{
    BIO *bio, *b64;
    int decodeLen = strlen(input);
    if (decodeLen <= 0)
    {
        *out_length = 0;
        return NULL;
    }
    unsigned char* buffer = (unsigned char*)malloc(decodeLen + 1);
    if (!buffer)
    {
        *out_length = 0;
        return NULL;
    }

    bio = BIO_new_mem_buf(input, -1);
    b64 = BIO_new(BIO_f_base64());
    bio = BIO_push(b64, bio);
    BIO_set_flags(bio, BIO_FLAGS_BASE64_NO_NL);

    *out_length = BIO_read(bio, buffer, decodeLen);
    if (*out_length < 0 || *out_length > decodeLen)
    {
        free(buffer);
        BIO_free_all(bio);
        *out_length = 0;
        return NULL;
    }
    BIO_free_all(bio);

    return buffer;
}

static bool writeAllToFd(int fd, const char* data, size_t len)
{
    size_t off = 0;
    while (off < len)
    {
        ssize_t n = write(fd, data + off, len - off);
        if (n <= 0)
        {
            return false;
        }
        off += (size_t)n;
    }
    return true;
}

// Writes data to a temp file, then renames it into place so a concurrent
// reader only ever observes the complete file, never a partial one.
static bool writeFileAtomic(const char* path, const char* data, size_t len)
{
    std::string tmp = std::string(path) + ".tmp";
    int fd = open(tmp.c_str(), O_WRONLY | O_CREAT | O_TRUNC, S_IRUSR | S_IWUSR);
    if (fd < 0)
    {
        return false;
    }
    bool ok = writeAllToFd(fd, data, len) && (fsync(fd) == 0);
    close(fd);
    if (!ok || rename(tmp.c_str(), path) != 0)
    {
        unlink(tmp.c_str());
        return false;
    }
    return true;
}

// Generation is serialized with an exclusive lock so the key and IV are always
// created together as a pair. A concurrent caller across all packages either
// waits and then observes both complete files, or generates them itself; both
// files are published atomically (temp file + rename). First writer wins.
bool AES_GenerateAndSaveKeys(const char* keyFile, const char* ivFile)
{
    if (mkdir(aesKeyDir, S_IRWXU) != 0 && errno != EEXIST)
    {
        return false;
    }

    int lockFd = open(aesKeyLockFile, O_WRONLY | O_CREAT, S_IRUSR | S_IWUSR);
    if (lockFd < 0)
    {
        return false;
    }
    if (flock(lockFd, LOCK_EX) != 0)
    {
        close(lockFd);
        return false;
    }

    // Another package may have finished generating while we waited on the lock.
    if (access(keyFile, F_OK) == 0 && access(ivFile, F_OK) == 0)
    {
        flock(lockFd, LOCK_UN);
        close(lockFd);
        return true;
    }

    unsigned char key[AES_MAX_KEY_LENGTH];
    unsigned char iv[AES_MAX_IV_LENGTH];
    char* encodedKey = NULL;
    char* encodedIV = NULL;
    bool ok = false;

    if (RAND_bytes(key, AES_MAX_KEY_LENGTH) == 1 &&
        RAND_bytes(iv, AES_MAX_IV_LENGTH) == 1)
    {
        encodedKey = base64_encode(key, AES_MAX_KEY_LENGTH);
        encodedIV = base64_encode(iv, AES_MAX_IV_LENGTH);
    }

    // Publish the IV first, then the key last: readers gate on both files, so
    // writing the key last guarantees the IV is already complete on disk.
    if (encodedKey && encodedIV &&
        writeFileAtomic(ivFile, encodedIV, strlen(encodedIV)))
    {
        ok = writeFileAtomic(keyFile, encodedKey, strlen(encodedKey));
    }

    free(encodedKey);
    free(encodedIV);

    if (!ok)
    {
        unlink(keyFile);
        unlink(ivFile);
    }

    flock(lockFd, LOCK_UN);
    close(lockFd);
    return ok;
}

int AES_GetKeyFromFile(const char* filename, unsigned char* buffer,
                       int buffer_size)
{
    FILE* file = fopen(filename, "rb");
    if (!file)
    {
        return -1;
    }

    fseek(file, 0, SEEK_END);
    long file_size = ftell(file);
    fseek(file, 0, SEEK_SET);
    if (file_size <= 0)
    {
        fclose(file);
        return -1;
    }

    char* encoded = (char*)malloc(file_size + 1);
    if (!encoded)
    {
        fclose(file);
        return -1;
    }

    size_t nread = fread(encoded, 1, file_size, file);
    encoded[nread] = '\0';
    fclose(file);

    int out_len;
    unsigned char* decoded = base64_decode(encoded, &out_len);
    free(encoded);

    if (out_len != buffer_size)
    {
        free(decoded);
        return -1;
    }

    memcpy(buffer, decoded, buffer_size);
    free(decoded);

    return 0;
}

std::string encryptString(const std::string& plaintext)
{
    FILE* keyFile = fopen(aesKeyFile, "rb");
    FILE* ivFile = fopen(aesIVFile, "rb");
    if (!keyFile || !ivFile)
    {
        if (keyFile)
            fclose(keyFile);
        if (ivFile)
            fclose(ivFile);
        if (!AES_GenerateAndSaveKeys(aesKeyFile, aesIVFile))
        {
            std::cerr << "Failed to generate AES key/IV files" << std::endl;
            return "";
        }
    }
    else
    {
        fclose(keyFile);
        fclose(ivFile);
    }

    unsigned char key[AES_MAX_KEY_LENGTH];
    unsigned char iv[AES_MAX_IV_LENGTH];

    if (AES_GetKeyFromFile(aesKeyFile, key, AES_MAX_KEY_LENGTH) < 0)
    {
        std::cerr << "Failed to read AES key" << std::endl;
        return "";
    }

    if (AES_GetKeyFromFile(aesIVFile, iv, AES_MAX_IV_LENGTH) < 0)
    {
        std::cerr << "Failed to read AES IV" << std::endl;
        return "";
    }

    EVP_CIPHER_CTX* ctx = EVP_CIPHER_CTX_new();
    if (!ctx)
    {
        std::cerr << "Failed to create EVP context" << std::endl;
        return "";
    }

    if (1 != EVP_EncryptInit_ex(ctx, EVP_aes_256_cbc(), NULL, key, iv))
    {
        std::cerr << "Failed to initialize encryption" << std::endl;
        EVP_CIPHER_CTX_free(ctx);
        return "";
    }

    int len;
    int ciphertext_len;
    std::vector<unsigned char> ciphertext(
        plaintext.size() + EVP_MAX_BLOCK_LENGTH);

    if (1 != EVP_EncryptUpdate(
                 ctx, ciphertext.data(), &len,
                 reinterpret_cast<const unsigned char*>(plaintext.c_str()),
                 plaintext.length()))
    {
        std::cerr << "Encryption update failed" << std::endl;
        EVP_CIPHER_CTX_free(ctx);
        return "";
    }
    ciphertext_len = len;

    if (1 != EVP_EncryptFinal_ex(ctx, ciphertext.data() + len, &len))
    {
        std::cerr << "Encryption finalization failed" << std::endl;
        EVP_CIPHER_CTX_free(ctx);
        return "";
    }
    ciphertext_len += len;

    EVP_CIPHER_CTX_free(ctx);
    char* b64 = base64_encode(ciphertext.data(), ciphertext_len);
    if (!b64)
    {
        std::cerr << "Base64 encoding failed" << std::endl;
        return "";
    }
    std::string encoded(b64);
    free(b64);

    return encoded;
}
