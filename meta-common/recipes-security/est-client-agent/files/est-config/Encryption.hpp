// AES-256-CBC helpers for encrypting the EST client password at rest.
//
// Mirrors the scheme used by the radiusclient package: the plaintext is
// AES-256-CBC encrypted and base64 encoded before it is written to the
// config file, using a random key/IV that are generated once and stored
// (base64 encoded) under /etc/credstore.encrypted, shared by all packages.
// est-enroll.sh decrypts at point of use.
#pragma once

#include <fcntl.h>
#include <openssl/bio.h>
#include <openssl/buffer.h>
#include <openssl/evp.h>
#include <openssl/rand.h>
#include <sys/stat.h>
#include <unistd.h>

#include <cerrno>
#include <cstdio>
#include <cstring>
#include <string>
#include <vector>

namespace est::crypto
{

// Shared AES key/IV location used by every package (EST + RADIUS) so a single
// key encrypts all secrets at rest. First writer wins; the rest only read it.
inline constexpr const char* aesKeyDir = "/etc/credstore.encrypted";
inline constexpr const char* aesKeyFile = "/etc/credstore.encrypted/AESKey";
inline constexpr const char* aesIVFile = "/etc/credstore.encrypted/AESIV";

inline constexpr int aesKeyLength = 32; // 256 bits
inline constexpr int aesIVLength = 16;  // 128 bits

inline char* base64Encode(const unsigned char* input, int length)
{
    BIO* b64 = BIO_new(BIO_f_base64());
    BIO* bio = BIO_new(BIO_s_mem());
    bio = BIO_push(b64, bio);

    BIO_set_flags(bio, BIO_FLAGS_BASE64_NO_NL);
    BIO_write(bio, input, length);
    BIO_flush(bio);

    BUF_MEM* bufferPtr = nullptr;
    BIO_get_mem_ptr(bio, &bufferPtr);

    char* output = static_cast<char*>(malloc(bufferPtr->length + 1));
    if (output)
    {
        memcpy(output, bufferPtr->data, bufferPtr->length);
        output[bufferPtr->length] = '\0';
    }

    BIO_free_all(bio);
    return output;
}

inline unsigned char* base64Decode(const char* input, int* outLength)
{
    int decodeLen = static_cast<int>(strlen(input));
    if (decodeLen <= 0)
    {
        *outLength = 0;
        return nullptr;
    }

    unsigned char* buffer = static_cast<unsigned char*>(malloc(decodeLen + 1));
    if (!buffer)
    {
        *outLength = 0;
        return nullptr;
    }

    BIO* bio = BIO_new_mem_buf(input, -1);
    BIO* b64 = BIO_new(BIO_f_base64());
    bio = BIO_push(b64, bio);
    BIO_set_flags(bio, BIO_FLAGS_BASE64_NO_NL);

    *outLength = BIO_read(bio, buffer, decodeLen);
    if (*outLength < 0 || *outLength > decodeLen)
    {
        free(buffer);
        BIO_free_all(bio);
        *outLength = 0;
        return nullptr;
    }
    BIO_free_all(bio);

    return buffer;
}

inline bool writeAllToFd(int fd, const char* data, size_t len)
{
    size_t off = 0;
    while (off < len)
    {
        ssize_t n = write(fd, data + off, len - off);
        if (n <= 0)
        {
            return false;
        }
        off += static_cast<size_t>(n);
    }
    return true;
}

// Generate a random key/IV and persist them (base64, mode 0600). The key file
// is claimed atomically with O_CREAT|O_EXCL so only the first caller across all
// packages generates; concurrent callers get EEXIST and read the existing key.
inline bool generateAndSaveKeys()
{
    if (mkdir(aesKeyDir, S_IRWXU) != 0 && errno != EEXIST)
    {
        return false;
    }

    int keyFd =
        open(aesKeyFile, O_WRONLY | O_CREAT | O_EXCL, S_IRUSR | S_IWUSR);
    if (keyFd < 0)
    {
        return errno == EEXIST; // already created by another package
    }

    unsigned char key[aesKeyLength];
    unsigned char iv[aesIVLength];
    char* encodedKey = nullptr;
    char* encodedIV = nullptr;
    bool ok = false;

    if (RAND_bytes(key, aesKeyLength) == 1 && RAND_bytes(iv, aesIVLength) == 1)
    {
        encodedKey = base64Encode(key, aesKeyLength);
        encodedIV = base64Encode(iv, aesIVLength);
    }

    if (encodedKey && encodedIV &&
        writeAllToFd(keyFd, encodedKey, strlen(encodedKey)))
    {
        int ivFd =
            open(aesIVFile, O_WRONLY | O_CREAT | O_TRUNC, S_IRUSR | S_IWUSR);
        if (ivFd >= 0)
        {
            ok = writeAllToFd(ivFd, encodedIV, strlen(encodedIV));
            close(ivFd);
        }
    }

    close(keyFd);
    free(encodedKey);
    free(encodedIV);

    if (!ok)
    {
        unlink(aesKeyFile);
        unlink(aesIVFile);
    }
    return ok;
}

inline int getKeyFromFile(const char* filename, unsigned char* buffer,
                          int bufferSize)
{
    FILE* file = fopen(filename, "rb");
    if (!file)
    {
        return -1;
    }

    fseek(file, 0, SEEK_END);
    long fileSize = ftell(file);
    fseek(file, 0, SEEK_SET);
    if (fileSize <= 0)
    {
        fclose(file);
        return -1;
    }

    char* encoded = static_cast<char*>(malloc(fileSize + 1));
    if (!encoded)
    {
        fclose(file);
        return -1;
    }

    size_t read = fread(encoded, 1, fileSize, file);
    encoded[read] = '\0';
    fclose(file);

    int outLen = 0;
    unsigned char* decoded = base64Decode(encoded, &outLen);
    free(encoded);

    if (!decoded || outLen != bufferSize)
    {
        free(decoded);
        return -1;
    }

    memcpy(buffer, decoded, bufferSize);
    free(decoded);
    return 0;
}

// AES-256-CBC encrypt, base64 encode. Generates the key/IV on first use.
// Returns "" on failure (and for empty input).
inline std::string encryptString(const std::string& plaintext)
{
    if (plaintext.empty())
    {
        return "";
    }

    FILE* keyFile = fopen(aesKeyFile, "rb");
    FILE* ivFile = fopen(aesIVFile, "rb");
    if (!keyFile || !ivFile)
    {
        if (keyFile)
        {
            fclose(keyFile);
        }
        if (ivFile)
        {
            fclose(ivFile);
        }
        if (!generateAndSaveKeys())
        {
            return "";
        }
    }
    else
    {
        fclose(keyFile);
        fclose(ivFile);
    }

    unsigned char key[aesKeyLength];
    unsigned char iv[aesIVLength];
    if (getKeyFromFile(aesKeyFile, key, aesKeyLength) < 0 ||
        getKeyFromFile(aesIVFile, iv, aesIVLength) < 0)
    {
        return "";
    }

    EVP_CIPHER_CTX* ctx = EVP_CIPHER_CTX_new();
    if (!ctx)
    {
        return "";
    }

    std::string result;
    std::vector<unsigned char> ciphertext(
        plaintext.size() + EVP_MAX_BLOCK_LENGTH);
    int len = 0;
    int ciphertextLen = 0;

    if (EVP_EncryptInit_ex(ctx, EVP_aes_256_cbc(), nullptr, key, iv) == 1 &&
        EVP_EncryptUpdate(
            ctx, ciphertext.data(), &len,
            reinterpret_cast<const unsigned char*>(plaintext.data()),
            static_cast<int>(plaintext.size())) == 1)
    {
        ciphertextLen = len;
        if (EVP_EncryptFinal_ex(ctx, ciphertext.data() + len, &len) == 1)
        {
            ciphertextLen += len;
            char* b64 = base64Encode(ciphertext.data(), ciphertextLen);
            if (b64)
            {
                result.assign(b64);
                free(b64);
            }
        }
    }

    EVP_CIPHER_CTX_free(ctx);
    return result;
}

// base64 decode, AES-256-CBC decrypt. Returns "" on failure or if the key/IV
// files are missing (e.g. a value that was never encrypted through this path).
inline std::string decryptString(const std::string& b64Ciphertext)
{
    if (b64Ciphertext.empty())
    {
        return "";
    }

    unsigned char key[aesKeyLength];
    unsigned char iv[aesIVLength];
    if (getKeyFromFile(aesKeyFile, key, aesKeyLength) < 0 ||
        getKeyFromFile(aesIVFile, iv, aesIVLength) < 0)
    {
        return "";
    }

    int ciphertextLen = 0;
    unsigned char* ciphertext =
        base64Decode(b64Ciphertext.c_str(), &ciphertextLen);
    if (!ciphertext || ciphertextLen <= 0)
    {
        free(ciphertext);
        return "";
    }

    EVP_CIPHER_CTX* ctx = EVP_CIPHER_CTX_new();
    if (!ctx)
    {
        free(ciphertext);
        return "";
    }

    std::string result;
    std::vector<unsigned char> plaintext(ciphertextLen + EVP_MAX_BLOCK_LENGTH);
    int len = 0;
    int plaintextLen = 0;

    if (EVP_DecryptInit_ex(ctx, EVP_aes_256_cbc(), nullptr, key, iv) == 1 &&
        EVP_DecryptUpdate(ctx, plaintext.data(), &len, ciphertext,
                          ciphertextLen) == 1)
    {
        plaintextLen = len;
        if (EVP_DecryptFinal_ex(ctx, plaintext.data() + len, &len) == 1)
        {
            plaintextLen += len;
            result.assign(reinterpret_cast<char*>(plaintext.data()),
                          plaintextLen);
        }
    }

    EVP_CIPHER_CTX_free(ctx);
    free(ciphertext);
    return result;
}

} // namespace est::crypto
