#ifndef LIBPAM_HELPER_
#define LIBPAM_HELPER_

#include <fcntl.h>
#include <sys/stat.h>
#include <sys/types.h>

#define WAIT_INFINITE_TIME -1
#define WAIT_NONE_TIME 0

#define PAM_HELPER_Q "/var/PAMHelper"
#define DEL_USER_Q "/var/DELPAMQ"

/* PAM UIDs */
#define IPMI_FIRST_UID 1000
#define IPMI_LAST_UID 1999
#define LDAP_FIRST_UID 2000
#define LDAP_LAST_UID 2999
#define AD_FIRST_UID 3000
#define AD_LAST_UID 3999
#define RADIUS_FIRST_UID 9000
#define RADIUS_LAST_UID 9999

/* PAM Helper Actions */
#define ADD_PAM_USER 1
#define GET_USERINFO_BY_NAME 2
#define GET_USERINFO_BY_UID 3
#define DEL_PAM_USER 4
#define PAM_RESPONSE 0x80

/* PAM Helper Return Codes */
#define INVALID_TBL_TYPE -1
#define INVALID_ACTION_REQUEST -2
#define PAM_USER_NOT_FOUND -3
#define PAM_USER_ADDED_SUCCESSFULLY 1
#define PAM_USER_RETRIEVED_SUCCESSFULLY 2
#define PAM_USER_DELETED_SUCCESSFULLY 3

#define TRUE 1
#define FALSE 0
#define MAX_SHELL_NAME_LENGTH 25
#define NSS_RADIUS_Q "/var/NSSRADIUSQ"
#define WAIT_1000_MS 1000
#define USER_DIR "/home"
/* Unprivileged "users" group, used when no valid RADIUS privilege is known */
#define RADIUS_USER_GID 100
/* RADIUS privilege numbers: 1=admin, 2=operator, 3=user, 4=noaccess */
#define RADIUS_PRIV_MIN 1
#define RADIUS_PRIV_MAX 4
#define NUM_OF_PAM_USERS 16

/* PAM Table Info */
typedef struct {
  unsigned int index;
  unsigned int uid;
  unsigned int first_uid;
  unsigned int last_uid;
} __attribute__((packed)) tblinfo_t;

#define PAMH_CREATE_Q(QUEUE)                                                   \
  umask(0020);                                                                 \
  if (-1 == mkfifo(QUEUE, 0775) && (errno != EEXIST)) {                        \
    printf(" %s : error creating queue %s\n", __FILE__, QUEUE);                \
  }

#define PAMH_OPEN_Q(QUEUE, handle) handle = pipe_open(QUEUE, O_RDWR)

#define PAMH_GET_FROM_Q(buf, size, handle, perr)                               \
  {                                                                            \
    int readlen = 0, left, len;                                                \
    left = size;                                                               \
    while (left > 0) {                                                         \
      len = pipe_read(handle, (unsigned char *)buf + readlen, left);           \
      if (len < 0) {                                                           \
        if (errno == EAGAIN) {                                                 \
          continue;                                                            \
        } else {                                                               \
          *perr = -1;                                                          \
          break;                                                               \
        }                                                                      \
      }                                                                        \
      readlen += len;                                                          \
      left -= len;                                                             \
    }                                                                          \
    *perr = readlen;                                                           \
  }

#define PAMH_ADD_TO_Q(buf, size, handle, perr)                                 \
  *perr = pipe_write(handle, buf, size)

/* Adding string to buffer and
 *  * providing the buffer ptr to reference ptr.
 *  * Only for NSS functions: needs errnop in scope, returns TRYAGAIN/ERANGE
 *  * when the caller's buffer is too small so glibc retries larger. */
#define ADD_STRTOBUF_REF(ref_ptr, str, init_buf, buffer, buflen)               \
  do {                                                                         \
    if ((buffer - init_buf + strlen(str)) >= buflen) {                         \
      *errnop = ERANGE;                                                        \
      return NSS_STATUS_TRYAGAIN;                                              \
    }                                                                          \
    snprintf(buffer, buflen, "%s", str);                                       \
    ref_ptr = buffer;                                                          \
    buffer = buffer + strlen(buffer) + 1;                                      \
  } while (0)

#define QUEUE_NAME 64
#define PAM_USERNAME 64

/* PAM Helper Table - Supported PAM types */
#define NUM_OF_TBLTYPES 3
enum pam_usr_tbltype { PAM_LDAP_TBL = 0, PAM_AD_TBL, PAM_RADIUS_TBL };

/* PAM User Details */
typedef struct {
  char name[PAM_USERNAME + 1 + 3]; // +1 For NULL +3 for alignment
  unsigned int priv;
  unsigned int uid;
} __attribute__((packed)) pamusr_t;

/* PAM User Req/Res Info */
typedef struct {
  unsigned int action;
  enum pam_usr_tbltype pt;
  char srcq[QUEUE_NAME];
  int ret;
  pamusr_t usr;
  unsigned int checksum;
} __attribute__((packed)) pamusrpkt_t;

int pipe_open(const char *pathname, int flags);
ssize_t pipe_write(int fd, const void *buf, size_t count);
int pipe_close(int hFile);
int pipe_select(int nfds, fd_set *readfds, fd_set *writefds, fd_set *exceptfds,
                struct timeval *timeout);
ssize_t pipe_read(int fd, void *buf, size_t count);
extern int post_pam_userinfo(pamusrpkt_t *pu, char *queue);
extern int get_pam_userinfo(pamusrpkt_t *pu, char *queue, int handle,
                            unsigned int num_ms);
extern void remove_pam_user(char *uname, int table);
unsigned int calculate_checksum(const pamusrpkt_t *pkt);
#endif /* LIBPAM_HELPER_ */
