// Deterministic in-memory stand-in for libmtp. Never linked into the application.
#include <stdlib.h>
#include <string.h>
#include <assert.h>
#include <unistd.h>
#include <libmtp.h>
static LIBMTP_mtpdevice_t dev;
static LIBMTP_devicestorage_t store = {.id=9, .MaxCapacity=10000000, .FreeSpaceInBytes=8000000, .StorageDescription="内部存储"};
static LIBMTP_file_t rows[32];
static char payload[32][8192];
static unsigned last;
static LIBMTP_error_t failure;
static int failed;
void LIBMTP_Init(void) {}
LIBMTP_error_number_t LIBMTP_Detect_Raw_Devices(LIBMTP_raw_device_t **out,int *n) {
    *n=1; *out=calloc(1,sizeof(**out)); return LIBMTP_ERROR_NONE;
}
LIBMTP_mtpdevice_t *LIBMTP_Open_Raw_Device_Uncached(LIBMTP_raw_device_t *raw) {return &dev;}
void LIBMTP_Release_Device(LIBMTP_mtpdevice_t *d){}
char *LIBMTP_Get_Modelname(LIBMTP_mtpdevice_t *d){return strdup("Test Android");}
int LIBMTP_Get_Storage(LIBMTP_mtpdevice_t *d,int order){d->storage=&store;return 0;}
LIBMTP_file_t *LIBMTP_new_file_t(void){return calloc(1,sizeof(LIBMTP_file_t));}
void LIBMTP_destroy_file_t(LIBMTP_file_t *f){free(f->filename);free(f);}
void LIBMTP_Clear_Errorstack(LIBMTP_mtpdevice_t *d){failed=0;}
LIBMTP_error_t *LIBMTP_Get_Errorstack(LIBMTP_mtpdevice_t *d){return failed?&failure:NULL;}
LIBMTP_file_t *LIBMTP_Get_Filemetadata(LIBMTP_mtpdevice_t *d,uint32_t id){
    if(!id || id>last || !rows[id].filename) return NULL;
    LIBMTP_file_t *f=LIBMTP_new_file_t(); *f=rows[id]; f->filename=strdup(rows[id].filename);return f;
}
LIBMTP_file_t *LIBMTP_Get_Files_And_Folders(LIBMTP_mtpdevice_t *d,uint32_t sid,uint32_t parent) {
    assert(sid==9 && parent!=0);
    if(getenv("TRANSTOANY_TEST_UNPLUG")) {failed=1;return NULL;}
    LIBMTP_file_t *items=NULL;
    for(unsigned i=1;i<=last;i++) if(rows[i].filename && rows[i].parent_id==(parent==UINT32_MAX?0:parent)){
        LIBMTP_file_t *f=LIBMTP_Get_Filemetadata(d,i); f->next=items; items=f;
    }
    return items;
}
uint32_t LIBMTP_Create_Folder(LIBMTP_mtpdevice_t *d,char *name,uint32_t parent,uint32_t sid){
    assert(++last<32);
    rows[last]=(LIBMTP_file_t){.filename=strdup(name),.item_id=last,.parent_id=parent,.storage_id=sid,.filetype=LIBMTP_FILETYPE_FOLDER};
    return last;
}
int LIBMTP_Set_File_Name(LIBMTP_mtpdevice_t *d,LIBMTP_file_t *f,const char *name){
    free(rows[f->item_id].filename);rows[f->item_id].filename=strdup(name);return 0;
}
int LIBMTP_Delete_Object(LIBMTP_mtpdevice_t *d,uint32_t id){free(rows[id].filename);rows[id].filename=NULL;return 0;}
int LIBMTP_Send_File_From_File_Descriptor(LIBMTP_mtpdevice_t *d,int fd,LIBMTP_file_t *f,LIBMTP_progressfunc_t cb,const void *ctx) {
    assert(f->filesize<=8192);
    f->item_id=LIBMTP_Create_Folder(d,f->filename,f->parent_id,f->storage_id);
    rows[last].filetype=f->filetype;rows[last].filesize=f->filesize;
    if(read(fd,payload[last],f->filesize)!=(ssize_t)f->filesize)return -1;
    return cb(f->filesize+24,f->filesize+24,ctx)?-1:0;
}
int LIBMTP_Get_File_To_File_Descriptor(LIBMTP_mtpdevice_t *d,uint32_t id,int fd,LIBMTP_progressfunc_t cb,const void *ctx){
    size_t size=rows[id].filesize;
    if(cb(16,size+16,ctx))return -1;
    if(write(fd,payload[id],size)!=(ssize_t)size)return -1;
    return cb(size+16,size+16,ctx)?-1:0;
}
