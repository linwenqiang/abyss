"""将已有整屏的继承约束和实际生成指令一起检查，输出送给绘图工具的完整文本。"""
import argparse
import json
import hashlib
import re
import unicodedata
from pathlib import Path

def require(condition, message):
    if not condition:
        raise ValueError(message)


def filled(value):
    return isinstance(value, str) and bool(value.strip())


def normalize(value):
    return " ".join(unicodedata.normalize("NFKC", value).casefold().split())


# Only waive a direct prohibition next to the matched phrase. A subsequent
# suggestion must still be checked, even on the same line.
NEGATED = re.compile(
    r"(?:禁止|不要|不能|不得|避免|不许|不可|无需|不应|切勿|不)"
    r"(?:再|将其|进行|把时间|将时间)?(?:改成|改为|变成|变为|换成|设为|使用|出现|调整为)?\s*$"
    r"|\b(?:do not|don't|never|avoid|without|no)\s+"
    r"(?:(?:switch|change|convert|turn|set|revert)(?:\s+\w+)?\s+(?:to|into)\s+|use\s+)?$"
)
SCALE = re.compile(
    r"(?:建筑者|主角|角色|人物|英雄|hero(?:es)?|builder(?:s)?|characters?)"
    r"(?:高度|身高|占屏|占比|占|仅|约|为|的|全图|画面|整图|全屏|屏幕|整屏|全画幅|调到|设为|调整为|缩至|"
    r"\s|:|=|at|about|of|the|image|screen|full|height|to|is|are|only|around){0,20}"
    r"(?P<ratio>百分之[零一二三四五六七八九十两点\d]+|\d+(?:\.\d+)?\s*%)"
)


def check_inheritance(plan, active):
    sample = json.loads(Path(__file__).with_name("雨隙继承.json").read_text("utf-8-sig"))
    root = Path(__file__).resolve().parents[1]
    if (root / plan["原稿"]).resolve() != (root / sample["原稿"]).resolve():
        return
    for key, rules in sample["继承"].items():
        if key in plan["修改"]:
            continue  # reviewer checks the user's actual decision, not the field alone
        actual = plan["继承"].get(key)
        require(actual and actual[0] == rules[0],
                f"{key} 的既有描述或保护项缺失。若已获准改变，请明确移入修改范围。")
        # Keep older briefs usable while applying today's extra checks.
        active.extend((key, term) for term in rules[1:] if term not in actual[1:])


def conflict_terms(line, rules):
    value = normalize(line)
    for key, term in rules:
        literal = normalize(term)
        expr = re.escape(literal)
        if literal.isascii():
            expr = r"(?<![a-z])" + expr + r"(?![a-z])"
        for hit in re.finditer(expr, value):
            if not NEGATED.search(value[:hit.start()]):
                yield f"{key} 与「{term}」冲突"
    if any(key == "单位尺度" for key, _ in rules):
        for hit in SCALE.finditer(value):
            ratio = hit["ratio"].replace(" ", "")
            if ratio in {"百分之十", "百分之10"} or (ratio.endswith("%") and float(ratio[:-1]) == 10):
                continue
            if not NEGATED.search(value[:hit.start()]):
                yield f"单位尺度出现新占比「{ratio}」，需对照原稿和获准范围"


def rain_master():
    sample = json.loads(Path(__file__).with_name("雨隙继承.json").read_text("utf-8-sig"))
    path = Path(__file__).resolve().parents[1] / sample["原稿"]
    if hashlib.sha256(path.read_bytes()).hexdigest() != "597d4d831066582cddb636763c6a01c5f1cbbc6bc1cbe6e9681789c0a0dc75e2":
        raise ValueError("雨隙守口定稿内容变动，请核实获准母版，重新标定固定区与战场位置")
    return path


def rain_variant(plan):
    # 旧计划没有显式模式。只兼容历史雨隙机位描述，不推断其他项目的机位授权。
    return ({"机位", "界面", "角色与建筑", "单位尺度"} <= plan["继承"].keys()
            and "生态" in plan["修改"]
            and plan["继承"]["机位"][0].startswith("精确复制参考图的斜俯视投影、画面四边、焦距"))


def compile_prompt(plan, actual=None, *, rain_eco=False):
    require(isinstance(plan, dict) and set(plan) == {"原稿", "继承", "修改", "探索", "指令"},
            "请按雨隙继承.json 填写五项，避免遗漏指令")
    require(filled(plan["原稿"]) and filled(plan["指令"]), "须指定原稿和本次完整指令")
    lines = []
    seen = set()
    rules = []
    for group in ("继承", "修改", "探索"):
        items = plan[group]
        require(isinstance(items, dict) and (items or group == "探索"), f"检查{group}范围")
        for key, value in items.items():
            require(filled(key) and normalize(key) not in seen, f"重复或空白范围：{key}")
            seen.add(normalize(key))
            if group == "继承":
                require(isinstance(value, list) and len(value) >= 2 and all(map(filled, value)),
                        f"{key} 应填写继承描述及冲突短语")
                rules.extend((key, term) for term in value[1:])
                value = value[0]
            require(filled(value), f"{key} 缺少描述")
            lines.append(f"{group}【{key}】{value}")
    prompt = "\n".join([*lines, plan["指令"]])
    if rain_eco or rain_variant(plan):
        source = Path(__file__).resolve().parents[1] / plan["原稿"]
        require(source.resolve() == rain_master().resolve(), "同机位生态必须直接引用雨隙守口定稿，不能沿用上轮候选")
        require({"机位", "界面", "角色与建筑", "单位尺度"} <= plan["继承"].keys()
                and "生态" in plan["修改"], "雨隙生态须继承机位、界面、角色与建筑、单位尺度，并明确修改生态")
    check_inheritance(plan, rules)
    # Check each field separately. Negation in one field cannot exempt another.
    hits = [issue for line in [*lines, plan["指令"]] for issue in conflict_terms(line, rules)]
    require(not hits, "；".join(dict.fromkeys(hits)))
    if actual is not None:
        require(actual == prompt, "实际指令与检查文本不一致，请重查完整输入")
    return prompt


def main():
    from 整屏送审 import read_frame

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("plan", type=Path)
    parser.add_argument("--rain-eco", action="store_true", help="强制按雨隙守口同机位生态核对")
    parser.add_argument("--actual", type=Path, help="核对待提交的纯指令文本，不含报告头")
    args = parser.parse_args()
    try:
        plan = json.loads(args.plan.read_text("utf-8-sig"))
        raw = args.actual.read_text("utf-8-sig") if args.actual else None
        prompt = compile_prompt(plan, actual=raw, rain_eco=args.rain_eco)
        path = Path(__file__).resolve().parents[1] / plan["原稿"]
        read_frame(path)
    except (ValueError, OSError) as error:
        parser.error(str(error))
    print(f"原稿 SHA256 {hashlib.sha256(path.read_bytes()).hexdigest()}")
    print(f"指令 SHA256 {hashlib.sha256(prompt.encode()).hexdigest()}")
    print("实际指令逐字一致" if args.actual else "未核对外部待提交文本")
    print(f"参考图 {path}\n已查范围与已知冲突短语，仍须人工逐项核对。\n--- 完整指令 ---")
    print(prompt)


if __name__ == "__main__":
    main()
