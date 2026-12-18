// Local exports never replace an existing file. Keep temporary output outside the
// input tree by rejecting archive destinations inside any selected directory.
use image::ImageFormat;
use std::{
    fs::{self, File},
    io::{self, Write},
    path::{Path, PathBuf},
};
use zip::{write::SimpleFileOptions, ZipWriter};

fn archive_item(out: &mut ZipWriter<File>, source: &Path, name: &str) -> io::Result<()> {
    let meta = source.symlink_metadata()?;
    #[cfg(windows)]
    {
        use std::os::windows::fs::MetadataExt;
        if meta.file_attributes() & 0x400 != 0 {
            return Err(io::Error::other(
                "Archive regular files and folders without junctions or links.",
            ));
        }
    }
    let options = SimpleFileOptions::default().large_file(meta.len() >= u32::MAX as u64);
    if meta.is_dir() {
        out.add_directory(format!("{name}/"), options)?;
        for entry in fs::read_dir(source)? {
            let child = entry?.path();
            let part = leaf(&child)?;
            archive_item(out, &child, &format!("{name}/{part}"))?;
        }
    } else if meta.is_file() {
        out.start_file(name, options)?;
        io::copy(&mut File::open(source)?, out)?;
    } else {
        return Err(io::Error::other(
            "Archive only regular files and folders, without links.",
        ));
    }
    Ok(())
}
fn leaf(path: &Path) -> io::Result<&str> {
    path.file_name()
        .and_then(|s| s.to_str())
        .filter(|s| !s.contains(['\\', ':', '/']))
        .ok_or_else(|| io::Error::other("Unsupported file name in archive"))
}
fn write_new(path: &Path, write: impl FnOnce(File) -> io::Result<()>) -> io::Result<()> {
    let file = File::create_new(path).map_err(|error| {
        if error.kind() == io::ErrorKind::AlreadyExists {
            io::Error::new(
                error.kind(),
                format!("{} already exists. Choose another folder.", path.display()),
            )
        } else {
            error
        }
    })?;
    let result = write(file);
    if result.is_err() {
        let _ = fs::remove_file(path);
    }
    result
}
pub fn export(paths: &[PathBuf], dest: &Path, kind: i32) -> io::Result<()> {
    if paths.is_empty() {
        return Err(io::Error::other("Select a file first."));
    }
    let dir = dest.canonicalize()?;
    if kind == 0 {
        for src in paths {
            if dir.starts_with(src.canonicalize()?) {
                return Err(io::Error::other(
                    "Choose a folder outside the items being compressed.",
                ));
            }
        }
        let name = if paths.len() == 1 {
            format!("{}.zip", leaf(&paths[0])?)
        } else {
            "FlickTray.zip".into()
        };
        write_new(&dir.join(name), |file| {
            let mut out = ZipWriter::new(file);
            for path in paths {
                archive_item(&mut out, path, leaf(path)?)?;
            }
            out.finish()?.sync_all()
        })
    } else {
        let (ext, format) = if kind == 1 {
            ("png", ImageFormat::Png)
        } else {
            ("jpg", ImageFormat::Jpeg)
        };
        for path in paths {
            let filename = path
                .file_name()
                .ok_or_else(|| io::Error::other("Select an image file."))?;
            let output = dir.join(filename).with_extension(ext);
            let image = image::open(path).map_err(io::Error::other)?;
            write_new(&output, |mut file| {
                if kind == 1 {
                    image.write_to(&mut file, format)
                } else {
                    image.to_rgb8().write_to(&mut file, format)
                }
                .map_err(io::Error::other)?;
                file.flush()
            })?;
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn preserves_sources_and_conflicts() {
        let root = std::env::temp_dir().join(format!("flicktray-export-{}", std::process::id()));
        let from = root.join("input");
        let to = root.join("output");
        fs::create_dir_all(&from).unwrap();
        fs::create_dir_all(&to).unwrap();
        let img = from.join("photo.png");
        image::RgbImage::new(10, 12).save(&img).unwrap();
        export(&[img.clone()], &to, 2).unwrap();
        assert_eq!(
            image::image_dimensions(to.join("photo.jpg")).unwrap(),
            (10, 12)
        );
        assert!(export(&[img.clone()], &to, 2).is_err());
        export(&[to.join("photo.jpg")], &to, 1).unwrap();
        assert_eq!(
            image::image_dimensions(to.join("photo.png")).unwrap(),
            (10, 12)
        );
        assert!(export(&[from.clone()], &from, 0).is_err());
        export(&[from.clone()], &to, 0).unwrap();
        let mut archive = zip::ZipArchive::new(File::open(to.join("input.zip")).unwrap()).unwrap();
        assert!(archive.by_name("input/photo.png").is_ok());
        drop(archive);
        assert!(img.exists());
        fs::remove_dir_all(root).unwrap();
    }
}
