#!/usr/bin/env python3
"""
从原版《三国霸业》目录 (j:\sgby) 提取 Big5 编码的明文配置表，
清洗脏行后输出结构化 UTF-8 JSON 到 j:\codex-sgby\game\data\。
"""

import json
import os
import re
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
SGBY_DIR = Path(os.environ.get("SGBY_DIR", r"j:\sgby"))
OUT_DIR = REPO_ROOT / "game" / "data"


def read_big5_lines(path: Path) -> list[str]:
    raw = path.read_bytes()
    text = raw.decode("cp950", errors="replace")
    return text.splitlines()


def to_int(val: str, default: int = 0) -> int:
    val = val.strip().rstrip(";")
    try:
        return int(float(val))
    except ValueError:
        return default


def to_float(val: str, default: float = 0.0) -> float:
    val = val.strip().rstrip(";")
    try:
        return float(val)
    except ValueError:
        return default


def parse_castles() -> list[dict]:
    lines = read_big5_lines(SGBY_DIR / "castle.txt")
    castles = []
    for line in lines[1:]:
        parts = [p.strip() for p in line.split("\t") if p.strip() != ""]
        if len(parts) < 16:
            continue
        name = parts[0]
        if not name or name[0].isdigit():
            continue
        cid = to_int(parts[1])
        if cid <= 0:
            continue
        x = to_int(parts[14])
        y = to_int(parts[15])
        castles.append({
            "id": cid,
            "name": name,
            "house_attr": to_int(parts[2]),
            "scale": to_int(parts[3]),
            "population": to_int(parts[4]),
            "gold": to_int(parts[5]),
            "food": to_int(parts[6]),
            "reserve_soldiers": to_int(parts[7]),
            "dev": to_int(parts[8]),
            "commerce": to_int(parts[9]),
            "order": to_int(parts[10]),
            "dev_max": to_int(parts[11]),
            "commerce_max": to_int(parts[12]),
            "order_max": to_int(parts[13]),
            "map_x": x,
            "map_y": y,
            "has_valid_pos": (x > 0 or y > 0),
        })
    return castles


def parse_soldiers() -> list[dict]:
    lines = read_big5_lines(SGBY_DIR / "soldier.txt")
    soldiers = []
    for line in lines[1:]:
        parts = [p.strip() for p in line.split("\t") if p.strip() != ""]
        if len(parts) < 15:
            continue
        name = parts[0]
        if not name or name[0].isdigit():
            continue
        sid = to_int(parts[1])
        # Classify soldier archetype for 2.5D sprite & AI behavior
        archetype = "infantry"
        if any(k in name for k in ("騎", "龍騎")):
            archetype = "cavalry"
        elif any(k in name for k in ("弓", "弩", "射")):
            archetype = "archer"
        elif any(k in name for k in ("槍", "娘子")):
            archetype = "spearman"
        elif any(k in name for k in ("軍師", "學士")):
            archetype = "strategist"
        elif any(k in name for k in ("投石",)):
            archetype = "catapult"
        elif any(k in name for k in ("船", "水軍", "水兵")):
            archetype = "navy"
        elif any(k in name for k in ("箭塔",)):
            archetype = "tower"
        elif any(k in name for k in ("車", "流民")):
            archetype = "wagon"

        soldiers.append({
            "id": sid,
            "name": name,
            "archetype": archetype,
            "attack": to_int(parts[2]),
            "defense": to_int(parts[3]),
            "speed": to_int(parts[4]),
            "range_min": to_int(parts[5]),
            "range_max": to_int(parts[6]),
            "attack_interval": to_int(parts[7]),
            "vision": to_int(parts[8]),
            "upgrade_to": to_int(parts[9]),
            "attr": to_int(parts[10]),
            "sea_unit_id": to_int(parts[11]),
            "projectile_type": to_int(parts[12]),
            "ai_style": to_int(parts[13]),
            "footprint": to_int(parts[14]),
        })
    return soldiers


def parse_magics() -> list[dict]:
    lines = read_big5_lines(SGBY_DIR / "magic.txt")
    magics = []
    for idx, line in enumerate(lines[1:]):
        parts = [p.strip() for p in line.split("\t") if p.strip() != ""]
        if len(parts) < 14:
            continue
        name = parts[0]
        if not name:
            continue
        magics.append({
            "id": idx,
            "name": name,
            "damage": to_int(parts[1]),
            "mp_cost": to_int(parts[2]),
            "ally_buff": to_int(parts[3]),
            "enemy_debuff": to_int(parts[4]),
            "move_effect": to_int(parts[5]),
            "aoe_radius": to_int(parts[6]),
            "cast_range": to_int(parts[7]),
            "target_side": to_int(parts[8]),  # 1=enemy, 2=ally
            "magic_type": to_int(parts[9]),   # 0=martial/heal, 1=elemental, 2=buff/debuff, 3=status
            "hits_or_single": to_int(parts[10]),
            "is_line": to_int(parts[11]) == 1,
            "target_mode": to_int(parts[12]),
            "duration": to_int(parts[13]),
        })
    return magics


def parse_generals() -> list[dict]:
    lines = read_big5_lines(SGBY_DIR / "general.txt")
    if not lines:
        return []
    skill_keys = [
        "fire_1", "fire_2", "fire_3",
        "rock_1", "rock_2", "rock_3",
        "thunder_1", "thunder_2", "thunder_3",
        "slash_1", "slash_2", "slash_3",
        "spear_1", "spear_2", "spear_3",
        "arrow_1", "arrow_2", "arrow_3",
        "persuade", "inspire", "shout", "confuse", "ultimate",
    ]
    generals = []
    for line in lines[1:]:
        parts = [p.strip() for p in line.split("\t") if p.strip() != ""]
        if len(parts) < 48:
            continue
        name = parts[0]
        if not name or name[0].isdigit():
            continue
        gid = to_int(parts[1])
        if gid <= 0:
            continue
        skills = {}
        for i, key in enumerate(skill_keys):
            unlock_lv = to_int(parts[13 + i])
            if unlock_lv > 0:
                skills[key] = unlock_lv
        generals.append({
            "id": gid,
            "name": name,
            "portrait_id": to_int(parts[2]),
            "lord_id": to_int(parts[3]),
            "location": to_int(parts[4]),
            "leadership": to_int(parts[5]),
            "soldier_id": to_int(parts[6]),
            "level": to_int(parts[7]),
            "troops": to_int(parts[8]),
            "force": to_int(parts[9]),
            "intellect": to_int(parts[10]),
            "loyalty": to_int(parts[11]),
            "exp": to_int(parts[12]),
            "skills": skills,
            "max_troops": to_int(parts[47]),
            "max_force": to_int(parts[48]) if len(parts) > 48 else to_int(parts[9]),
            "max_intellect": to_int(parts[49]) if len(parts) > 49 else to_int(parts[10]),
        })
    return generals


def parse_history() -> list[dict]:
    lines = read_big5_lines(SGBY_DIR / "History.txt")
    records = []
    for line in lines[1:]:
        parts = [p.strip() for p in line.split("\t") if p.strip() != ""]
        if len(parts) < 9:
            continue
        records.append({
            "name": parts[0],
            "general_id": to_int(parts[1]),
            "faction_id": to_int(parts[2]),
            "year": to_int(parts[3]),
            "month": to_int(parts[4]),
            "day": to_int(parts[5]),
            "era_flag": to_int(parts[6]),
            "type": to_int(parts[7]),
            "dialog": to_int(parts[8]),
        })
    return records


def parse_config() -> dict:
    # Structured representation of j:\sgby\config.txt rules
    lines = read_big5_lines(SGBY_DIR / "config.txt")
    data_rows = []
    for line in lines:
        stripped = line.strip()
        if not stripped or stripped.startswith("#"):
            continue
        # Remove inline comments starting with #
        code = stripped.split("#")[0].strip()
        if not code:
            continue
        tokens = [t.rstrip(";") for t in re.split(r"\s+", code) if t.rstrip(";")]
        if tokens:
            data_rows.append(tokens)

    castle_scales = []
    scale_names = ["山寨", "小城", "中城", "大城", "巨城"]
    for i in range(min(5, len(data_rows))):
        row = data_rows[i]
        castle_scales.append({
            "scale": i,
            "label": scale_names[i],
            "castle_hp": to_int(row[0]),
            "gate_hp": to_int(row[1]),
            "dev_max": to_int(row[2]),
            "commerce_max": to_int(row[3]),
            "order_max": to_int(row[4]),
            "pop_max": to_int(row[5]),
            "pop_min": to_int(row[6]),
            "reserve_max": to_int(row[7]),
        })

    return {
        "castle_scales": castle_scales,
        "politic_ref": {
            "dev_divisor": 2000,
            "commerce_divisor": 2000,
            "order_divisor": 2000,
            "recruit_divisor": 30,
        },
        "general_level_exp": [0, 50, 110, 180, 260, 350, 450, 560, 680, 810, 950, 1100, 1300, 1550, 1850, 2200, 3000],
        "alarm_radius": [10, 8, 6, 6],
        "pursue_radius": [63, 15, 10, 5],
        "repair": {
            "freq_days": 2,
            "gold_cost": 5,
            "hp_gain": 10,
            "min_hp_rate_for_arrows": 15,
        },
        "population_growth": {
            "x_data": 8.0,
            "y_data": 550.0,
            "z_data": 3.0,
        },
        "policy_cost": {
            "dev_gold": 10,
            "commerce_gold": 10,
            "recruit_order_drop_per_soldiers": 120,
        },
        "mayor_bonus": {
            "gold_div": 110.0,
            "food_div": 400.0,
        },
        "food_price": 0.1,
        "ai_check_days": [25, 15, 8],
        "difficulty_weight": [50, 100, 150],
    }


def build_mvp_scenarios() -> dict:
    """
    构建《一统天下》简化版与全境版开局剧本，
    直接使用原版 castle.txt 和 general.txt 的真实 ID。
    """
    factions = [
        {"id": 0, "name": "在野/中立", "leader_id": 0, "color": "#8E939B", "is_player": False},
        {"id": 1, "name": "劉備軍", "leader_id": 1, "color": "#2EBD59", "is_player": True},
        {"id": 2, "name": "曹操軍", "leader_id": 16, "color": "#2F80ED", "is_player": False},
        {"id": 3, "name": "孫權軍", "leader_id": 31, "color": "#E63946", "is_player": False},
        {"id": 4, "name": "袁紹軍", "leader_id": 117, "color": "#F2C94C", "is_player": False},
        {"id": 5, "name": "呂布軍", "leader_id": 81, "color": "#9B51E0", "is_player": False},
        {"id": 6, "name": "劉表軍", "leader_id": 182, "color": "#1ABC9C", "is_player": False},
        {"id": 7, "name": "馬騰軍", "leader_id": 124, "color": "#F2994A", "is_player": False},
    ]

    # 15 座核心名城简化版（ID 均已核对自原版 general.txt / castle.txt）
    core_15_castles = [
        # 河北 / 袁紹
        {"castle_id": 5, "faction_id": 4, "generals": [131, 56, 30]},         # 南皮：顏良、文醜、張郃
        {"castle_id": 7, "faction_id": 4, "generals": [117, 191, 145]},       # 鄴：袁紹、審配、許攸
        # 中原 / 曹操
        {"castle_id": 10, "faction_id": 2, "generals": [16, 20, 22, 23]},     # 陳留：曹操、夏侯惇、荀彧、郭嘉
        {"castle_id": 17, "faction_id": 2, "generals": [18, 19, 21, 24]},     # 許昌：曹仁、曹洪、夏侯淵、典韋
        {"castle_id": 11, "faction_id": 0, "generals": []},                   # 洛陽：空城爭奪點
        # 關中 / 馬騰
        {"castle_id": 12, "faction_id": 7, "generals": [124, 13, 29, 133]},   # 長安：馬騰、馬超、龐德、張繡
        # 徐州 / 呂布 & 劉備
        {"castle_id": 15, "faction_id": 5, "generals": [81, 28, 237, 152]},   # 下邳：呂布、張遼、高順、陳宮
        {"castle_id": 16, "faction_id": 1, "generals": [1, 2, 3, 5, 9]},      # 小沛：劉備、關羽、張飛、趙雲、諸葛亮
        {"castle_id": 19, "faction_id": 1, "generals": [8, 10, 11]},          # 汝南：徐庶、黃忠、魏延
        {"castle_id": 21, "faction_id": 0, "generals": []},                   # 新野：空城
        # 荊州 / 劉表
        {"castle_id": 22, "faction_id": 6, "generals": [182, 196, 12]},       # 襄陽：劉表、蔡瑁、龐統
        {"castle_id": 24, "faction_id": 6, "generals": [164, 26]},            # 江陵：黃祖、賈詡
        # 江東 / 孫權
        {"castle_id": 29, "faction_id": 0, "generals": []},                   # 壽春：淮南空城
        {"castle_id": 30, "faction_id": 3, "generals": [31, 32, 34, 40, 41]}, # 建業：孫權、孫策、周瑜、太史慈、黃蓋
        {"castle_id": 31, "faction_id": 3, "generals": [33, 38, 42, 43]},     # 吳：程普、甘寧、呂蒙、陸遜
    ]

    return {
        "factions": factions,
        "scenarios": [
            {
                "id": "zhongyuan_mvp",
                "name": "群雄割據・中原逐鹿（15城簡化版）",
                "start_year": 196,
                "start_month": 1,
                "start_day": 1,
                "player_faction_id": 1,
                "castle_setups": core_15_castles,
                "include_all_valid_castles": False,
            },
            {
                "id": "all_china_38",
                "name": "一統天下・全境38城",
                "start_year": 196,
                "start_month": 1,
                "start_day": 1,
                "player_faction_id": 1,
                "castle_setups": core_15_castles,
                "include_all_valid_castles": True,
            },
        ],
    }


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    datasets = {
        "config.json": parse_config(),
        "castles.json": parse_castles(),
        "soldiers.json": parse_soldiers(),
        "magics.json": parse_magics(),
        "generals.json": parse_generals(),
        "history.json": parse_history(),
        "scenarios.json": build_mvp_scenarios(),
    }

    for filename, payload in datasets.items():
        target = OUT_DIR / filename
        target.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")
        size_info = len(payload) if isinstance(payload, list) else len(payload.keys())
        print(f"Wrote {target} ({size_info} entries)")


if __name__ == "__main__":
    main()
