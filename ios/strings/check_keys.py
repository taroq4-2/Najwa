"""Fails when the iPhone code uses a string key that no Localizable.strings defines.
Looks at literal keys only: T("key"…), Text(t: "key"), SectionTitle(key: "key"), Label(t: "key").
Run from the repository root: python ios/strings/check_keys.py"""
import glob, re, sys

defined = set(re.findall(r'^"([^"]+)" =', open('ios/Najwa/Shared/en.lproj/Localizable.strings', encoding='utf-8').read(), re.M))
call = re.compile(r'(?:\bT\(|Text\(t:\s*|SectionTitle\(key:\s*|Label\(t:\s*|LocalizedStringResource\()"([A-Za-z][A-Za-z0-9_.]*)"')
missing = {}
for f in sorted(glob.glob('ios/Najwa/**/*.swift', recursive=True) + glob.glob('ios/NajwaWidget/**/*.swift', recursive=True) + glob.glob('ios/NajwaWatch/**/*.swift', recursive=True)):
    for n, line in enumerate(open(f, encoding='utf-8'), 1):
        for k in call.findall(line):
            if k not in defined and not k.endswith(("_", ".")):  # a prefix joined to a value
                missing.setdefault(k, f"{f}:{n}")
for k, where in sorted(missing.items()):
    print(f"missing string: {k}  ({where})")
print(f"{len(missing)} missing of {len(defined)} defined")
sys.exit(1 if missing else 0)
