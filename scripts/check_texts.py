"""Every text used with values is given as many as it has places for, in all seven languages. Exits with 1 when one is not."""
import pathlib, re, sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
FOLDERS = ["values", "values-en", "values-in", "values-ur", "values-bn", "values-hi", "values-tr"]
# Kept whole and filled in later, once the value is known.
RAW = {"row_alarm_all_23"}
HOLDER = re.compile(r"%(?:(\d+)\$)?0?\d*[ds]")


def places(text):
    text = text.replace("%%", "")
    found = [int(n) if n else i + 1 for i, n in enumerate(HOLDER.findall(text))]
    return max(found, default=0)


def arguments(source, start):
    """The number of values after the first comma, up to the closing bracket that ends the call; None when it cannot be known."""
    depth, count, i, quote, empty = 0, 0, start, None, True
    while i < len(source):
        ch = source[i]
        if quote:
            if ch == "\\":
                i += 1
            elif ch == "$" and source[i + 1:i + 2] == "{":
                inner, i = 1, i + 2
                while inner:
                    inner += {"{": 1, "}": -1}.get(source[i], 0)
                    i += 1
                continue
            elif ch == quote:
                quote = None
        elif ch in "\"'":
            quote, empty = ch, False
        elif ch in "([{":
            depth += 1
        elif ch in ")]}":
            if depth == 0:
                return count + (0 if empty else 1)
            depth -= 1
        elif ch == "," and depth == 0:
            count, empty = count + 1, True
            i += 1
            continue
        if not ch.isspace():
            empty = False
            if ch == "*" and depth == 0:
                return None
        i += 1
    return None


def main():
    texts = {}
    for folder in FOLDERS:
        for path in (ROOT / "app/src/main/res" / folder).glob("*.xml"):
            for name, body in re.findall(r'<string name="([^"]+)"[^>]*>(.*?)</string>', path.read_text(encoding="utf-8"), re.S):
                texts.setdefault(name, {})[folder] = places(body)
    wrong = 0
    for name, by in texts.items():
        if len(set(by.values())) > 1:
            wrong += 1
            print("languages differ:", name, by)
    call = re.compile(r"\b(?:stringResource|numberText|say|getString|text|filled)\(R\.string\.(\w+)\s*([,)])")
    for path in (ROOT / "app/src/main/kotlin").rglob("*.kt"):
        source = path.read_text(encoding="utf-8")
        for m in call.finditer(source):
            need = max(texts.get(m[1], {"": 0}).values())
            given = 0 if m[2] == ")" else arguments(source, m.end())
            if given is not None and given != need and m[1] not in RAW:
                wrong += 1
                print(f"{path.relative_to(ROOT)}:{source.count(chr(10), 0, m.start()) + 1}: {m[1]} has {need} places, given {given}")
    print("wrong:", wrong)
    return 1 if wrong else 0


if __name__ == "__main__":
    sys.exit(main())
