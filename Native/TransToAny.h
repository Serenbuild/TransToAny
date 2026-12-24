#pragma once
#include <stdint.h>
#include <stddef.h>
// All pointers are borrowed for the duration of their synchronous call only.
// 1 model, 2 storage(id,free,capacity), 3 row(id,size,mtime,isFolder),
// 4 current file(index,count), 5 progress(bytes,total,bytes/sec,seconds),
// 6 error, 7 committed item, 8 batch summary(count,bytes).
typedef void (*TransferEvent)(void *, int32_t, const char *, uint64_t, uint64_t, uint64_t, uint64_t);
void transtoany_prepare(void);
void transtoany_cancel(void);
// 1 connect, 2 list, 3 upload, 4 download, 5 mkdir, 6 rename, 7 remove file, 8 close.
// Input is a list of NUL-terminated UTF-8 strings. Parent 0 denotes root.
int32_t transtoany_run(int32_t, uint32_t, uint32_t, const uint8_t *, size_t, TransferEvent, void *);
