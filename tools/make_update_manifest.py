"""Generate update.json for Neon Mahjong Parlor full releases and hot-patch releases."""
import argparse
import hashlib
import json
from datetime import date
from pathlib import Path

REPO = "xuda-ye-math/Mahjong"


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def main() -> None:
    ap = argparse.ArgumentParser(description="Build update.json manifest for GitHub Releases")
    ap.add_argument("--version", required=True, help="Release version (e.g. 0.3.6 or 0.3.7)")
    ap.add_argument("--tag", default="", help="GitHub tag name (defaults to v<version>)")
    ap.add_argument("--out", default="dist/update.json", help="Output JSON path")
    ap.add_argument("--patch", default="", help="Optional delta .pck path for hot-patchable release")
    ap.add_argument("--base-versions", default="0.3.6", help="Comma-separated compatible base versions")
    ap.add_argument("--engine", default="4.7.2", help="Required Godot engine X.Y.Z version")
    ap.add_argument("--notes-zh", default="", help="Chinese release notes")
    ap.add_argument("--notes-en", default="", help="English release notes")
    args = ap.parse_args()

    ver = args.version.lstrip("vV").strip()
    tag = args.tag.strip() or f"v{ver}"

    notes = {}
    if args.notes_zh:
        notes["zh_CN"] = args.notes_zh
    if args.notes_en:
        notes["en"] = args.notes_en

    manifest: dict = {
        "version": ver,
        "published": date.today().isoformat(),
        "notes": notes,
        "full": {
            "url": f"https://github.com/{REPO}/releases/tag/{tag}",
        },
    }

    if args.patch:
        pck_path = Path(args.patch)
        if not pck_path.is_file():
            raise FileNotFoundError(f"Patch pack not found: {pck_path}")
        bases = [b.strip().lstrip("vV") for b in args.base_versions.split(",") if b.strip()]
        manifest["patch"] = {
            "url": f"https://github.com/{REPO}/releases/download/{tag}/{pck_path.name}",
            "sha256": sha256_file(pck_path),
            "size": pck_path.stat().st_size,
            "base_versions": bases,
            "engine": args.engine.strip(),
        }

    out_path = Path(args.out)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Wrote {out_path} (version={ver}, tag={tag}, patch={'yes' if args.patch else 'no'})")


if __name__ == "__main__":
    main()
