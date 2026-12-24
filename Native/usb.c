// Keep libmtp's struct layout and ownership rules behind the installed C header.
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <libmtp.h>

typedef void (*row_cb)(void *, uint32_t, const char *, uint64_t, uint64_t, int32_t);

void *usb_open(int *status) {
    static int initialized;
    if (!initialized) { LIBMTP_Init(); initialized = 1; }
    int count = 0;
    LIBMTP_raw_device_t *list = NULL;
    LIBMTP_error_number_t err = LIBMTP_Detect_Raw_Devices(&list, &count);
    LIBMTP_mtpdevice_t *dev = NULL;
    *status = (err == LIBMTP_ERROR_NO_DEVICE_ATTACHED || err == LIBMTP_ERROR_NONE) ? 1 : 4;
    if (err == LIBMTP_ERROR_NONE && count == 1) {
        dev = LIBMTP_Open_Raw_Device_Uncached(list);
        *status = 2;
    } else if (count > 1) *status = 3;
    free(list);
    return dev;
}
void usb_close(void *dev) { LIBMTP_Release_Device(dev); }

int usb_info(LIBMTP_mtpdevice_t *dev, row_cb cb, void *ctx) {
    char *model = LIBMTP_Get_Modelname(dev);
    cb(ctx, 0, model ? model : "Android", 0, 0, 0);
    free(model);
    if (LIBMTP_Get_Storage(dev, LIBMTP_STORAGE_SORTBY_NOTSORTED) < 0 || !dev->storage) return -1;
    for (LIBMTP_devicestorage_t *s=dev->storage; s; s=s->next)
        cb(ctx, s->id, s->StorageDescription ? s->StorageDescription : "Android",
           s->FreeSpaceInBytes, s->MaxCapacity, 0);
    return 0;
}

int usb_list(LIBMTP_mtpdevice_t *dev, uint32_t sid, uint32_t parent, row_cb cb, void *ctx) {
    LIBMTP_Clear_Errorstack(dev);
    LIBMTP_file_t *f = LIBMTP_Get_Files_And_Folders(dev, sid, parent ? parent : LIBMTP_FILES_AND_FOLDERS_ROOT);
    int bad = LIBMTP_Get_Errorstack(dev) != NULL;
    while (f) {
        LIBMTP_file_t *next = f->next;
        if (!f->filename || !f->item_id || (f->storage_id && f->storage_id != sid)) bad = 1;
        else cb(ctx, f->item_id, f->filename, f->filesize, f->modificationdate > 0 ?
                (uint64_t)f->modificationdate : 0, f->filetype == LIBMTP_FILETYPE_FOLDER);
        LIBMTP_destroy_file_t(f);
        f = next;
    }
    return bad ? -1 : 0;
}

uint32_t usb_mkdir(void *dev, uint32_t sid, uint32_t parent, const char *name) {
    char *copy = strdup(name);
    if (!copy) return 0;
    uint32_t id = LIBMTP_Create_Folder(dev, copy, parent, sid);
    free(copy);
    return id;
}
int usb_rename(void *dev, uint32_t id, const char *name) {
    LIBMTP_file_t *f = LIBMTP_Get_Filemetadata(dev, id);
    if (!f) return -1;
    int result = LIBMTP_Set_File_Name(dev, f, name);
    LIBMTP_destroy_file_t(f);
    return result;
}
int usb_remove(void *dev, uint32_t id) { return LIBMTP_Delete_Object(dev, id); }

int usb_read(void *dev, uint32_t id, int fd, LIBMTP_progressfunc_t cb, const void *ctx) {
    return LIBMTP_Get_File_To_File_Descriptor(dev, id, fd, cb, ctx);
}
int usb_write(void *dev, uint32_t sid, uint32_t parent, const char *name, uint64_t bytes,
              int fd, LIBMTP_progressfunc_t cb, const void *ctx) {
    LIBMTP_file_t *f = LIBMTP_new_file_t();
    if (!f) return -1;
    f->filename = strdup(name);
    if (!f->filename) { LIBMTP_destroy_file_t(f); return -1; }
    f->storage_id = sid;
    f->parent_id = parent;
    f->filesize = bytes;
    // Generic object preserves the requested root instead of auto-routing to Music/Pictures.
    f->filetype = LIBMTP_FILETYPE_UNKNOWN;
    int result = LIBMTP_Send_File_From_File_Descriptor(dev, fd, f, cb, ctx);
    if (!result) {
        LIBMTP_file_t *check = LIBMTP_Get_Filemetadata(dev, f->item_id);
        if (!check || check->filesize != bytes || check->storage_id != sid ||
            !check->filename || strcmp(name, check->filename) ||
            (check->parent_id != parent && !(parent == 0 && check->parent_id == UINT32_MAX))) result = -2;
        if (check) LIBMTP_destroy_file_t(check);
    }
    LIBMTP_destroy_file_t(f);
    return result;
}
