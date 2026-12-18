"""只读汇总 Demo 03.3.1 的本机 F7 试玩记录。"""
import argparse
from pathlib import Path
import re
import sys


DEFAULT_DIR = (Path(__file__).resolve().parents[3] /
               "outputs/Y3-Abyss-Demo0331/Abyss0331/maps/EntryMap/script")
ITEMS = (
    ('start', '开着面板按 3，再按空格'),
    ('delay', 'F8 试玩调试，立即来敌'),
    ('build', 'B → Q，分两处放墙'),
    ('cost', '调施工时长，放墙再右键'),
    ('target', '鼠标移到巨蝎，再点右键'),
    ('reset', '按 R 重开，看地图和木料'),
)


def parse(raw):
    lines = raw.split(b"\n")
    if len(lines) != 9 or lines[-1]:
        raise ValueError("记录不完整或行数错误")
    head = re.fullmatch(rb"ABYSS0331 ([1-9][0-9]{0,8}) ([012]{6})", lines[0])
    if not head or lines[7] != b"END " + head[1]:
        raise ValueError("记录头或结尾序号错误")
    states = head[2].decode("ascii")
    notes = []
    for i, (key, _) in enumerate(ITEMS, 1):
        prefix = f"{i} {key} ".encode("ascii")
        if not lines[i].startswith(prefix):
            raise ValueError(f"第 {i} 项编号或键名错误")
        note = lines[i][len(prefix):]
        if states[i - 1] == "2":
            if not re.fullmatch(rb"[ -~]{1,800}", note) or note.strip() in (b"", b"-"):
                raise ValueError(f"第 {i} 项诊断无效")
            notes.append(note.decode("ascii"))
        elif note == b"-":
            notes.append(None)
        else:
            raise ValueError(f"第 {i} 项状态与诊断不符")
    return int(head[1]), states, notes


def report(directory):
    records = []
    warnings = []
    for slot in (1, 2):
        path = directory / f"abyss_checklist_0331_{slot}.txt"
        try:
            with path.open("rb") as stream:
                raw = stream.read(5121)  # 六条诊断加上所有固定字段应小于 5 KiB
            if len(raw) > 5120:
                raise ValueError("文件过大")
            records.append(parse(raw))
        except FileNotFoundError:
            continue
        except (OSError, ValueError) as exc:
            warnings.append(f"已忽略 {path.name}（{exc}）")
    for warning in warnings:
        print(warning)
    if not records:
        if warnings:
            print("没有有效记录，无法判断试玩结果。")
            return 1
        print("尚未反馈。未找到本版试玩记录。")
        states, notes = "000000", [None] * len(ITEMS)
    else:
        seq, states, notes = max(records, key=lambda row: row[0])
        if len(records) == 2 and records[0][0] == records[1][0] and records[0] != records[1]:
            print(f"序号 {seq} 的两份记录互相冲突，无法判断试玩结果。")
            return 1
        print(f"已读取有效记录，序号 {seq}。")
    for code, title in (("2", "未通过项"), ("0", "待测项"), ("1", "通过项")):
        print(f"{title}（{states.count(code)}）")
        for i, (_, name) in enumerate(ITEMS):
            if states[i] == code:
                print(f"  {i + 1}. {name}")
                if notes[i] is not None:
                    print(f"     {notes[i]}")
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", metavar="script目录", nargs="?",
                        type=Path, default=DEFAULT_DIR)
    sys.exit(report(parser.parse_args().directory))
