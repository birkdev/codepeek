// macOS ships libarchive (it is what /usr/bin/tar is built on) but not its headers.
// These are the few declarations the archive preview needs, copied from the
// library's public, stable C API.
#ifndef CODEPEEK_ARCHIVE_SHIM_H
#define CODEPEEK_ARCHIVE_SHIM_H

#include <stddef.h>
#include <stdint.h>
#include <sys/types.h>
#include <time.h>

struct archive;
struct archive_entry;

#define ARCHIVE_EOF 1
#define ARCHIVE_OK 0
#define ARCHIVE_RETRY (-10)
#define ARCHIVE_WARN (-20)
#define ARCHIVE_FAILED (-25)
#define ARCHIVE_FATAL (-30)

#define ARCHIVE_FORMAT_RAW 0x90000

struct archive *archive_read_new(void);
int archive_read_support_filter_all(struct archive *);
int archive_read_support_format_all(struct archive *);
int archive_read_support_format_raw(struct archive *);

// Reading through callbacks rather than archive_read_open_filename, so a listing
// that takes too long can be cut off from the read callback.
typedef ssize_t archive_read_callback(struct archive *, void *client_data, const void **buffer);
typedef int64_t archive_skip_callback(struct archive *, void *client_data, int64_t request);
typedef int64_t archive_seek_callback(struct archive *, void *client_data, int64_t offset, int whence);
int archive_read_set_read_callback(struct archive *, archive_read_callback *);
int archive_read_set_skip_callback(struct archive *, archive_skip_callback *);
int archive_read_set_seek_callback(struct archive *, archive_seek_callback *);
int archive_read_set_callback_data(struct archive *, void *client_data);
int archive_read_open1(struct archive *);

int archive_read_next_header(struct archive *, struct archive_entry **);
int archive_read_has_encrypted_entries(struct archive *);
int archive_read_free(struct archive *);

int archive_format(struct archive *);
const char *archive_format_name(struct archive *);
const char *archive_filter_name(struct archive *, int);
const char *archive_error_string(struct archive *);

const char *archive_entry_pathname(struct archive_entry *);
const char *archive_entry_pathname_utf8(struct archive_entry *);
mode_t archive_entry_filetype(struct archive_entry *);
int64_t archive_entry_size(struct archive_entry *);
int archive_entry_size_is_set(struct archive_entry *);
time_t archive_entry_mtime(struct archive_entry *);
int archive_entry_mtime_is_set(struct archive_entry *);

#endif
