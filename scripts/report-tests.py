import json
from pathlib import Path
import sys


def file_results(coverage, filename):
    matches = [
        entry
        for target in coverage["targets"]
        for entry in target["files"]
        if Path(entry["path"]).name == filename
    ]
    if len(matches) != 1 or matches[0]["executableLines"] == 0:
        raise ValueError(f"Expected one coverage entry with executable lines for {filename}")

    entry = matches[0]
    return entry["coveredLines"], entry["executableLines"]


def main(summary_path, coverage_path):
    summary = json.loads(Path(summary_path).read_text(encoding="utf-8"))
    coverage = json.loads(Path(coverage_path).read_text(encoding="utf-8"))
    passed = summary["passedTests"]
    failed = summary["failedTests"]
    skipped = summary["skippedTests"]

    print("## Результати ЛР10")
    print()
    print(f"Успішно — {passed}. З помилкою — {failed}. Пропущено — {skipped}.")
    print()
    print("| Клас | Покриті рядки | Виконувані рядки | Покриття |")
    print("| --- | ---: | ---: | ---: |")

    below_threshold = []
    for name in ("CatAPI", "CatCatalogViewModel"):
        covered, executable = file_results(coverage, f"{name}.swift")
        ratio = covered / executable
        print(f"| `{name}` | {covered} | {executable} | {ratio:.2%} |")
        if ratio < 0.5:
            below_threshold.append(name)

    if below_threshold:
        print()
        print("Менше ніж 50% покриття — " + ", ".join(below_threshold) + ".")
    if passed == 0 or failed or skipped or below_threshold:
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(*sys.argv[1:]))
