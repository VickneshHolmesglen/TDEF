"""Matched campaign scenarios. Read the shipped catalog for every run."""
import re
from engine import DATA


# Towers that hold or tie monsters for the others: tried alone and beside archers.
HELPERS = ("mire_maw", "duskbinder", "wardens_wall")


def field(text, key):
    match = re.search(rf'^{key} = &?"?([^"\r\n]+)', text, re.MULTILINE)
    if not match:
        raise ValueError(f"Missing resource field {key}")
    return match[1]


def campaign():
    entries = [p.read_text(encoding="utf8") for p in (DATA / "missions/entries").glob("*_entry.tres")]
    return [field(e, "mission_id") for e in sorted(entries, key=lambda e: int(field(e, "campaign_order")))]


def strategies():
    options = {"hero_only": ([], "")}
    for path in sorted((DATA / "towers/blueprints").glob("*.tres")):
        text = path.read_text(encoding="utf8")
        tower = field(text, "tower_id")
        if field(text, "projectile_type") == "AURA":
            options["archer+" + tower] = (["archer", "archer", tower], "")
        else:
            options[tower] = ([tower], "")
            if tower in HELPERS:
                options["archer+" + tower] = (["archer", "archer", tower], "")
    for first, second in [("archer", "frostbolt_turret"), ("venomdart_turret", "frostbolt_turret"),
                          ("firebolt_turret", "storm_turret"), ("longshot_sniper", "siege_cannon")]:
        options[first + "+" + second] = ([first, second], "")
    for skill in ("phys_cleave", "rng_volley", "elem_frostbolt", "elem_arc_lightning", "sup_rally"):
        options["skill_" + skill] = ([], skill)
    return options


def matrix(missions, names, seeds):
    options = strategies()
    for selected, catalog in ((missions, campaign()), (names, options), (seeds, seeds)):
        if not selected or set(selected).difference(catalog) or len(set(selected)) != len(selected):
            raise ValueError(f"Empty, unknown or duplicate selection {selected}. Choices: {list(catalog)}")
    if any(not 0 <= n <= 2**31 - 1 for n in seeds):
        raise ValueError("Seeds must be nonnegative 31-bit integers")
    return [dict(mission=m, seed=s, strategy=n, build=options[n][0], skill=options[n][1])
            for s in seeds for m in missions for n in names]
