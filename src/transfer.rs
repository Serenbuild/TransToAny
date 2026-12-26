use super::*;
use std::os::unix::fs::{MetadataExt, OpenOptionsExt};

#[derive(PartialEq, Eq)]
struct SourceStamp(u64, u64, u64, i64, i64, i64, i64);

impl SourceStamp {
    fn read(m: &fs::Metadata) -> Self {
        Self(m.dev(), m.ino(), m.len(), m.mtime(), m.mtime_nsec(), m.ctime(), m.ctime_nsec())
    }

    fn verify(&self, file: &File) -> Result<()> {
        let m = file.metadata().map_err(io)?;
        if m.is_file() && self == &Self::read(&m) {
            Ok(())
        } else {
            Err("changed".into())
        }
    }
}
use std::sync::atomic::AtomicU64;

fn io(_: std::io::Error) -> String {
    "local".into()
}
fn label(path: &Path) -> Result<&str> {
    path.file_name()
        .and_then(|s| s.to_str())
        .ok_or("name".into())
}
#[derive(Default)]
struct Plan {
    // Directories precede their children, including empty directories.
    sources: std::collections::VecDeque<SourceStamp>,
    entries: Vec<(PathBuf, Item)>,
    bytes: u64,
    count: u64,
}
impl Plan {
    fn add(&mut self, path: PathBuf, item: Item) -> Result<()> {
        active()?;
        valid(&item.name)?;
        if self.entries.len() >= 200_000 {
            return Err("limit".into());
        }
        if !item.dir {
            self.bytes = self.bytes.checked_add(item.bytes).ok_or("limit")?;
            self.count += 1;
        }
        self.entries.push((path, item));
        Ok(())
    }
    fn local(&mut self, path: &Path, depth: usize) -> Result<()> {
        active()?;
        if depth > 96 {
            return Err("limit".into());
        }
        let m = path.symlink_metadata().map_err(io)?;
        let name = label(path)?.to_owned();
        if !m.is_dir() && !m.is_file() {
            return Err(format!("link|{name}"));
        }
        if m.is_file() { self.sources.push_back(SourceStamp::read(&m)); }
        self.add(
            path.to_owned(),
            Item {
                id: 0,
                name,
                dir: m.is_dir(),
                bytes: m.len(),
                time: 0,
            },
        )?;
        if m.is_dir() {
            let mut names = HashSet::new();
            let mut children = vec![];
            for e in fs::read_dir(path).map_err(io)? {
                let child = e.map_err(io)?.path();
                let n = label(&child)?;
                if n == ".DS_Store" && child.symlink_metadata().map_err(io)?.is_file() {
                    continue;
                }
                ensure_new(&mut names, n)?;
                children.push(child);
            }
            children.sort();
            for child in children {
                self.local(&child, depth + 1)?
            }
        }
        Ok(())
    }
    fn remote(
        &mut self,
        device: &Device,
        s: u32,
        parent: &Path,
        items: Vec<Item>,
        depth: usize,
    ) -> Result<()> {
        if depth > 96 {
            return Err("limit".into());
        }
        let mut names = HashSet::new();
        for item in items {
            active()?;
            ensure_new(&mut names, &item.name)?;
            let path = parent.join(&item.name);
            if path.try_exists().map_err(io)? || path.is_symlink() {
                return Err(format!("exists|{}", item.name));
            }
            let (dir, id) = (item.dir, item.id);
            self.add(path.clone(), item)?;
            if dir {
                self.remote(device, s, &path, device.list(s, id)?, depth + 1)?
            }
        }
        Ok(())
    }
}
static NEXT: AtomicU64 = AtomicU64::new(1);
struct Partial(PathBuf, bool);
impl Drop for Partial {
    fn drop(&mut self) {
        if self.1 {
            let _ = fs::remove_file(&self.0);
        }
    }
}
fn save(path: &Path, bytes: u64, write: impl FnOnce(&File) -> Result<()>) -> Result<()> {
    let tmp = path.with_file_name(format!(
        ".transtoany-{}-{}.part",
        std::process::id(),
        NEXT.fetch_add(1, Ordering::Relaxed)
    ));
    let file = File::options()
        .write(true)
        .create_new(true)
        .mode(0o600)
        .open(&tmp)
        .map_err(io)?;
    #[allow(unused_mut)]
    let mut guard = Partial(tmp, true);
    write(&file)?;
    active()?;
    if file.metadata().map_err(io)?.len() != bytes {
        return Err("size".into());
    }
    file.sync_all().map_err(io)?;
    drop(file);
    // Atomically publish, never replace another file, even if created during transfer.
    #[cfg(target_os = "macos")]
    {
        use std::os::unix::ffi::OsStrExt;
        extern "C" {
            fn renamex_np(from: *const c_char, to: *const c_char, flags: u32) -> i32;
        }
        let src = CString::new(guard.0.as_os_str().as_bytes()).map_err(|_| "name")?;
        let dst = CString::new(path.as_os_str().as_bytes()).map_err(|_| "name")?;
        check(
            unsafe { renamex_np(src.as_ptr(), dst.as_ptr(), 4) },
            "publish",
        )?; // RENAME_EXCL
        guard.1 = false;
    }
    #[cfg(not(target_os = "macos"))]
    fs::hard_link(&guard.0, path).map_err(|_| "publish")?;
    Ok(())
}

impl Device {
    pub(super) fn upload(
        &self,
        s: u32,
        parent: u32,
        paths: Vec<&str>,
        mut names: HashSet<String>,
        sink: Sink,
    ) -> Result<()> {
        let mut plan = Plan::default();
        let mut roots = Vec::new();
        for path in paths {
            let path = Path::new(path);
            if !path.is_absolute() || path.is_symlink() {
                return Err("link".into());
            }
            let canonical = path.canonicalize().map_err(io)?;
            if roots.iter().any(|other: &PathBuf| {
                other.starts_with(&canonical) || canonical.starts_with(other)
            }) {
                return Err(format!("exists|{}", label(path)?));
            }
            roots.push(canonical);
            ensure_new(&mut names, label(path)?)?;
            plan.local(path, 0)?;
        }
        let mut folders = HashMap::<PathBuf, u32>::new();
        let mut meter = Meter::new(sink, plan.bytes);
        let mut index = 0;
        for (path, item) in plan.entries {
            active()?;
            let p = path
                .parent()
                .and_then(|k| folders.get(k))
                .copied()
                .unwrap_or(parent);
            if item.dir {
                let id = self.mkdir(s, p, &item.name)?;
                folders.insert(path, id);
                continue;
            }
            let name = valid(&item.name)?;
            #[cfg(target_os = "macos")]
            let nofollow = 0x100;
            #[cfg(not(target_os = "macos"))]
            let nofollow = 0x20000;
            let f = File::options()
                .read(true)
                .custom_flags(nofollow)
                .open(&path)
                .map_err(io)?;
            let stamp = plan.sources.pop_front().ok_or("changed")?;
            stamp.verify(&f)?;
            index += 1;
            sink.send(4, &item.name, index, plan.count, 0, 0);
            meter.size = item.bytes;
            meter.report(0, true);
            let rc = unsafe {
                usb_write(
                    self.0,
                    s,
                    p,
                    name.as_ptr(),
                    item.bytes,
                    f.as_raw_fd(),
                    tick,
                    (&mut meter as *mut Meter).cast(),
                )
            };
            if rc != 0 {
                active()?;
                return Err(format!(
                    "{}|{}",
                    if rc == -2 { "verify" } else { "upload" },
                    item.name
                ));
            }
            stamp.verify(&f)?;
            meter.report(item.bytes, true);
            meter.completed += item.bytes;
            sink.send(7, &item.name, index, item.bytes, 0, 0);
        }
        sink.send(8, "", index, meter.completed, 0, 0);
        Ok(())
    }
    pub(super) fn download(
        &self,
        s: u32,
        dest: &Path,
        ids: &[&str],
        rows: Vec<Item>,
        sink: Sink,
    ) -> Result<()> {
        if !dest.is_dir() {
            return Err("local".into());
        }
        let root = dest.canonicalize().map_err(io)?;
        let mut plan = Plan::default();
        let mut by_id: HashMap<_, _> = rows.into_iter().map(|i| (i.id, i)).collect();
        let mut picked = vec![];
        for id in ids {
            picked.push(
                by_id
                    .remove(&id.parse().map_err(|_| "input")?)
                    .ok_or("changed")?,
            );
        }
        plan.remote(self, s, &root, picked, 0)?;
        let mut meter = Meter::new(sink, plan.bytes);
        let mut index = 0;
        for (path, item) in plan.entries {
            active()?;
            let parent = path.parent().ok_or("local")?;
            if parent.canonicalize().map_err(io)? != parent {
                return Err("changed".into());
            }
            if item.dir {
                fs::create_dir(&path).map_err(io)?;
                continue;
            }
            index += 1;
            sink.send(4, &item.name, index, plan.count, 0, 0);
            meter.size = item.bytes;
            meter.report(0, true);
            save(&path, item.bytes, |f| {
                let rc = unsafe {
                    usb_read(
                        self.0,
                        item.id,
                        f.as_raw_fd(),
                        tick,
                        (&mut meter as *mut Meter).cast(),
                    )
                };
                active()?;
                check(rc, &format!("download|{}", item.name))
            })?;
            meter.report(item.bytes, true);
            meter.completed += item.bytes;
            sink.send(7, &item.name, index, item.bytes, 0, 0);
        }
        sink.send(8, "", index, meter.completed, 0, 0);
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::Write;
    fn temp() -> PathBuf {
        let p = std::env::temp_dir().join(format!(
            "transtoany-test-{}-{}",
            std::process::id(),
            NEXT.fetch_add(1, Ordering::Relaxed)
        ));
        fs::create_dir(&p).unwrap();
        p
    }
    #[test]
    fn rejects_path_traversal() {
        for bad in ["", ".", "..", "../escape", "a/b", "a:b", "a\\b", "a\n"] {
            assert!(valid(bad).is_err())
        }
        assert!(valid("视频 01.mp4").is_ok());
    }
    #[test]
    fn rejects_name_collisions() {
        let mut seen = HashSet::new();
        assert!(ensure_new(&mut seen, "Movie.MP4").is_ok());
        assert!(ensure_new(&mut seen, "movie.mp4").is_err());
    }
    #[test]
    fn same_length_replacement_is_rejected() {
        let d = temp();
        let path = d.join("source");
        fs::write(&path, b"old").unwrap();
        let mut plan = Plan::default();
        plan.local(&path, 0).unwrap();
        let stamp = plan.sources.front().unwrap();
        stamp.verify(&File::open(&path).unwrap()).unwrap();
        fs::rename(&path, d.join("original")).unwrap();
        fs::write(&path, b"new").unwrap();
        assert!(stamp.verify(&File::open(&path).unwrap()).is_err());
        fs::remove_dir_all(d).unwrap();
    }
    #[test]
    fn recursive_plan() {
        let d = temp();
        fs::create_dir(d.join("子目录")).unwrap();
        fs::write(d.join("子目录/.DS_Store"), "skip").unwrap();
        fs::write(d.join("子目录/001"), "abcd").unwrap();
        fs::create_dir(d.join("._draft")).unwrap();
        fs::write(d.join("._draft/._notes"), "xy").unwrap();
        fs::write(d.join("空"), "").unwrap();
        let mut plan = Plan::default();
        plan.local(&d, 0).unwrap();
        assert_eq!((plan.entries.len(), plan.count, plan.bytes), (6, 3, 6));
        std::os::unix::fs::symlink(&d, d.join("loop")).unwrap();
        assert!(Plan::default().local(&d, 0).is_err());
        fs::remove_dir_all(d).unwrap();
    }
    #[test]
    fn failed_and_successful_downloads() {
        let d = temp();
        let p = d.join("文件");
        assert!(save(&p, 8, |mut f| f.write_all(b"test").map_err(io)).is_err());
        assert!(save(&p, 0, |_| Err("cancel".into())).is_err());
        assert_eq!(fs::read_dir(&d).unwrap().count(), 0);
        save(&p, 2, |mut f| f.write_all(b"ok").map_err(io)).unwrap();
        assert!(save(&p, 0, |_| Ok(())).is_err());
        assert_eq!(fs::read(&p).unwrap(), b"ok");
        assert_eq!(fs::read_dir(&d).unwrap().count(), 1);
        fs::remove_dir_all(d).unwrap()
    }
}
