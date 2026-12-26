use std::{
    collections::{HashMap, HashSet},
    ffi::{c_char, c_void, CStr, CString},
    fs::{self, File},
    os::fd::AsRawFd,
    path::{Path, PathBuf},
    sync::{
        atomic::{AtomicBool, Ordering},
        Mutex,
    },
    time::Instant,
};
mod meter;
mod transfer;
use meter::{tick, Meter};
type Result<T> = std::result::Result<T, String>;
type Event = extern "C" fn(*mut c_void, i32, *const c_char, u64, u64, u64, u64);
type Row = extern "C" fn(*mut c_void, u32, *const c_char, u64, u64, i32);
type Progress = extern "C" fn(u64, u64, *const c_void) -> i32;
type Handle = *mut c_void;
extern "C" {
    fn usb_open(status: *mut i32) -> Handle;
    fn usb_close(d: Handle);
    fn usb_info(d: Handle, cb: Row, ctx: Handle) -> i32;
    fn usb_list(d: Handle, s: u32, p: u32, cb: Row, ctx: Handle) -> i32;
    fn usb_mkdir(d: Handle, s: u32, p: u32, name: *const c_char) -> u32;
    fn usb_rename(d: Handle, id: u32, name: *const c_char) -> i32;
    fn usb_remove(d: Handle, id: u32) -> i32;
    fn usb_read(d: Handle, id: u32, fd: i32, cb: Progress, ctx: *const c_void) -> i32;
    fn usb_write(
        d: Handle,
        s: u32,
        p: u32,
        name: *const c_char,
        size: u64,
        fd: i32,
        cb: Progress,
        ctx: *const c_void,
    ) -> i32;
}
#[derive(Clone, Copy)]
struct Sink(Event, Handle);
impl Sink {
    fn send(self, kind: i32, s: &str, a: u64, b: u64, c: u64, d: u64) {
        let msg = CString::new(s).unwrap_or_default();
        (self.0)(self.1, kind, msg.as_ptr(), a, b, c, d);
    }
}
#[derive(Clone)]
struct Item {
    id: u32,
    name: String,
    bytes: u64,
    time: u64,
    dir: bool,
}
#[derive(Default)]
struct Rows {
    items: Vec<Item>,
    invalid: bool,
    ids: HashSet<u32>,
    issue: Option<&'static str>,
}
extern "C" fn collect(ctx: Handle, id: u32, name: *const c_char, bytes: u64, time: u64, dir: i32) {
    let rows = unsafe { &mut *(ctx as *mut Rows) };
    if rows.invalid || rows.issue.is_some() { return; }
    if rows.items.len() >= 200_000 {
        rows.issue = Some("limit");
        return;
    }
    if name.is_null() || id == u32::MAX || !rows.ids.insert(id) {
        rows.issue = Some("listing");
        return;
    }
    let raw = unsafe { CStr::from_ptr(name) };
    if raw.to_bytes().len() > 4096 {
        rows.issue = Some("limit");
        return;
    }
    match raw.to_str() {
        Ok(n) => rows.items.push(Item {
            id,
            name: n.into(),
            bytes,
            time,
            dir: dir != 0,
        }),
        Err(_) => rows.invalid = true,
    }
}
fn check(code: i32, msg: &str) -> Result<()> {
    if code == 0 {
        Ok(())
    } else {
        Err(msg.into())
    }
}
fn valid(name: &str) -> Result<CString> {
    if name.trim().is_empty()
        || name == "."
        || name == ".."
        || name.contains(['/', '\\', ':'])
        || name.chars().any(char::is_control)
        || name.encode_utf16().count() > 254
    {
        return Err(format!("name|{name}"));
    }
    CString::new(name).map_err(|_| "name".into())
}
fn ensure_new(names: &mut HashSet<String>, name: &str) -> Result<CString> {
    let raw = valid(name)?;
    if !names.insert(name.to_lowercase()) {
        return Err(format!("exists|{name}"));
    }
    Ok(raw)
}
struct Device(Handle, HashSet<u32>);
// Access is serialized for the full request. libmtp callbacks run synchronously.
unsafe impl Send for Device {}
impl Drop for Device {
    fn drop(&mut self) {
        unsafe { usb_close(self.0) }
    }
}
impl Device {
    fn open(sink: Sink) -> Result<Self> {
        let mut status = 0;
        let ptr = unsafe { usb_open(&mut status) };
        if ptr.is_null() {
            return Err(match status {
                2 => "busy",
                3 => "multiple",
                4 => "usb",
                _ => "absent",
            }
            .into());
        }
        let mut device = Device(ptr, HashSet::new());
        let mut rows = Rows::default();
        check(
            unsafe { usb_info(ptr, collect, (&mut rows as *mut Rows).cast()) },
            "locked",
        )?;
        if rows.invalid || rows.issue.is_some() { return Err("locked".into()); }
        for i in rows.items {
            if i.id != 0 {
                device.1.insert(i.id);
            }
            sink.send(
                if i.id == 0 { 1 } else { 2 },
                &i.name,
                i.id as u64,
                i.bytes,
                i.time,
                0,
            );
        }
        if device.1.is_empty() {
            return Err("locked".into());
        }
        Ok(device)
    }
    fn list(&self, s: u32, p: u32) -> Result<Vec<Item>> {
        let mut r = Rows::default();
        check(
            unsafe { usb_list(self.0, s, p, collect, (&mut r as *mut Rows).cast()) },
            "listing",
        )?;
        if let Some(issue) = r.issue { return Err(issue.into()); }
        if r.ids.contains(&0) { return Err("listing".into()); }
        if r.invalid {
            return Err("encoding".into());
        }
        Ok(r.items)
    }
    fn mkdir(&self, s: u32, p: u32, name: &str) -> Result<u32> {
        let id = unsafe { usb_mkdir(self.0, s, p, valid(name)?.as_ptr()) };
        if id == 0 || id == u32::MAX {
            Err(format!("mkdir|{name}"))
        } else {
            Ok(id)
        }
    }
    fn command(&self, op: i32, s: u32, p: u32, args: Vec<&str>, sink: Sink) -> Result<()> {
        if !self.1.contains(&s) {
            return Err("locked".into());
        }
        let rows = self.list(s, p)?;
        let mut names: HashSet<_> = rows.iter().map(|i| i.name.to_lowercase()).collect();
        match (op, args.as_slice()) {
            (2, []) => {
                for i in rows {
                    sink.send(3, &i.name, i.id as u64, i.bytes, i.time, i.dir as u64)
                }
            }
            (3, [_, ..]) => return self.upload(s, p, args, names, sink),
            (4, [dest, ids @ ..]) if !ids.is_empty() => {
                return self.download(s, Path::new(dest), ids, rows, sink)
            }
            (5, [name]) => {
                ensure_new(&mut names, name)?;
                self.mkdir(s, p, name)?;
            }
            (6 | 7, [id, old, ..]) => {
                let id = id.parse::<u32>().map_err(|_| "input")?;
                let i = rows
                    .iter()
                    .find(|i| i.id == id && i.name == *old)
                    .ok_or("changed")?;
                if op == 6 {
                    let new = ensure_new(&mut names, args.get(2).ok_or("input")?)?;
                    check(unsafe { usb_rename(self.0, id, new.as_ptr()) }, "rename")?;
                } else if !i.dir {
                    check(unsafe { usb_remove(self.0, id) }, "remove")?;
                } else {
                    return Err("input".into());
                }
            }
            _ => return Err("input".into()),
        }
        Ok(())
    }
}
static DEVICE: Mutex<Option<Device>> = Mutex::new(None);
static CANCEL: AtomicBool = AtomicBool::new(false);
fn active() -> Result<()> {
    if CANCEL.load(Ordering::Relaxed) {
        Err("cancel".into())
    } else {
        Ok(())
    }
}
#[no_mangle]
pub extern "C" fn transtoany_prepare() {
    CANCEL.store(false, Ordering::Relaxed)
}
#[no_mangle]
pub extern "C" fn transtoany_cancel() {
    CANCEL.store(true, Ordering::Relaxed)
}
fn request(op: i32, s: u32, p: u32, raw: &[u8], sink: Sink) -> Result<()> {
    let mut session = DEVICE.lock().map_err(|_| "busy")?;
    if op == 8 || op == 1 {
        *session = None;
        if op == 1 {
            *session = Some(Device::open(sink)?);
        }
        return Ok(());
    }
    let args = std::str::from_utf8(raw)
        .map_err(|_| "encoding")?
        .split_terminator('\0')
        .collect();
    session
        .as_ref()
        .ok_or("absent")?
        .command(op, s, p, args, sink)
}
/// # Safety
/// Input and callback context must remain live during this synchronous call.
#[no_mangle]
pub unsafe extern "C" fn transtoany_run(
    op: i32,
    s: u32,
    p: u32,
    ptr: *const u8,
    len: usize,
    cb: Event,
    ctx: Handle,
) -> i32 {
    let raw = if len == 0 {
        &[]
    } else {
        std::slice::from_raw_parts(ptr, len)
    };
    let sink = Sink(cb, ctx);
    match request(op, s, p, raw, sink) {
        Ok(()) => 0,
        Err(msg) => {
            sink.send(6, &msg, 0, 0, 0, 0);
            -1
        }
    }
}

#[cfg(test)]
mod metadata_tests {
    use super::*;

    #[test]
    fn rejects_duplicate_ids_and_missing_metadata() {
        let name = CString::new("photo").unwrap();
        let mut rows = Rows::default();
        let ctx = (&mut rows as *mut Rows).cast();
        collect(ctx, 1, name.as_ptr(), 9, 0, 0);
        collect(ctx, 1, name.as_ptr(), 10, 0, 0);
        assert_eq!(rows.issue, Some("listing"));
        assert_eq!(rows.items.len(), 1);
        let mut other = Rows::default();
        collect((&mut other as *mut Rows).cast(), 2, std::ptr::null(), 0, 0, 0);
        assert_eq!(other.issue, Some("listing"));
    }
}
