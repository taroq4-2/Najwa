"""Bring the texts the two apps share by name to the wording of the iPhone app, in all seven languages.

Only names already in Android are touched, and only their words: the order and kind of each placeholder stay as Android has
them. KEEP lists the names whose Android wording is its own (another font, another gesture).
Run with --check to list what differs and change nothing.
"""
import html, pathlib, re, sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
LANGS = {"ar": "values", "en": "values-en", "id": "values-in", "ur": "values-ur", "bn": "values-bn", "hi": "values-hi", "tr": "values-tr"}
KEEP = {"after_prayer_card_title", "dhikr_tap_note_23", "lock_font_damascus", "lock_font_geeza", "lock_font_nile", "lock_font_rounded", "privacy_control_body", "q19_home_customize_help"}
HOLDER = re.compile(r"%(?:(\d+)\$)?(lld|ld|d|@|s)")


def ios(lang):
    out = {}
    text = (ROOT / f"ios/Najwa/Shared/{lang}.lproj/Localizable.strings").read_text(encoding="utf-8")
    for k, v in re.findall(r'^"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)"\s*;', text, re.M):
        out[k] = v.replace("\\n", "\n").replace('\\"', '"').replace("\\'", "'").replace("\\\\", "\\").replace("Necva", "Najwa")  # one spelling of the name in Turkish
    return out


def plain(v):
    return html.unescape(v).replace("\\n", "\n").replace("\\'", "'").replace('\\"', '"').replace("\\@", "@").replace("\\?", "?")


def kinds(v):
    """The placeholders by number, as (number, kind)."""
    return {int(n or i + 1): k for i, (n, k) in enumerate(HOLDER.findall(v))}


def main(check):
    changed = 0
    for lang, folder in LANGS.items():
        words = ios(lang)
        for path in sorted((ROOT / "app/src/main/res" / folder).glob("*.xml")):
            text = path.read_text(encoding="utf-8")

            def one(m):
                nonlocal changed
                name, old = m[2], m[4]
                if name in KEEP or name not in words:
                    return m[0]
                was, new = plain(old), words[name]
                have, want = kinds(was), kinds(new)
                if set(have) != set(want):
                    if re.sub(r"\s+", " ", HOLDER.sub("%", was)) != re.sub(r"\s+", " ", HOLDER.sub("%", new)):
                        print(f"SKIPPED {lang} {name}: other placeholders")
                    return m[0]
                count = 0

                def holder(h):
                    nonlocal count
                    count += 1
                    n = int(h[1] or count)
                    kind = have[n] if have[n] in "ds" else {"ld": "d", "lld": "d", "@": "s"}[have[n]]
                    return f"%{n}${kind}"
                new = HOLDER.sub(holder, new)
                if re.sub(r"\s+", " ", HOLDER.sub(lambda h: "%", was)).strip() == re.sub(r"\s+", " ", HOLDER.sub(lambda h: "%", new)).strip():
                    return m[0]
                changed += 1
                if check:
                    print(lang, name)
                    return m[0]
                body = new.replace("\\", "\\\\").replace("&", "&amp;").replace("<", "&lt;").replace("'", "\\'").replace('"', '\\"').replace("\n", "\\n")
                if body[:1] in "@?":
                    body = "\\" + body
                return m[1] + name + m[3] + body + m[5]
            fresh = re.sub(r'(<string name=")([^"]+)("[^>]*>)(.*?)(</string>)', one, text, flags=re.S)
            if fresh != text:
                path.write_text(fresh, encoding="utf-8", newline="\n")
    print(("differ: " if check else "changed: ") + str(changed))


if __name__ == "__main__":
    main("--check" in sys.argv)
