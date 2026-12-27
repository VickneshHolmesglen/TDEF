"""Standalone report. The tables and headline findings work with scripting disabled."""
from html import escape


def label(value):
    return escape(str(value).replace("_", " ").replace("+", " + ").title())


def table(name, title, note, rows, columns):
    headings = "".join(f'<th scope="col"><button>{escape(text)}</button></th>' for _, text in columns)
    body = []
    for row in rows:
        cells = []
        for key, _ in columns:
            val = row[key]
            if val is None:
                text = "–"
            elif isinstance(val, str):
                text = label(val)
            elif name == "coverage":
                tone = "all" if val == 100 else "none" if val == 0 else "some"
                text = f'<span class="cell {tone}">{val:g}%</span>'
            elif key.endswith("_pct"):
                text = f'<span class="bar" style="--p:{val}%">{val:.1f}%</span>'
            elif key == "delta_pp":
                text = f"{val:+.2f}"
            else:
                text = f"{val:,}"
            cells.append(f"<td>{text}</td>")
        body.append("<tr>" + "".join(cells) + "</tr>")
    return (f'<section id="{name}"><h2>{title}</h2><p>{escape(note)}</p>'
            f'<div class="scroll"><table aria-label="{title}"><thead><tr>{headings}</tr></thead>'
            f'<tbody>{"".join(body)}</tbody></table></div></section>')


def render(tables, summary, rows, defenses):
    waves = tables["waves"]
    scope = "Tower builds" if defenses else "All runs"
    seeds = ", ".join(str(int(n)) for n in sorted({r["seed"] for r in rows}))
    total = sum(len(r["waves"]) for r in rows)
    pages = []
    common = [("runs", "Trials"), ("wins", "Wins"), ("clean_pct", "Clean"),
              ("leaks", "Escapes"), ("leak_pct", "Escape rate"), ("boss_leaks", "Boss escapes")]
    pages.append(table("missions", "Missions",
                       f"{scope} only. A clean win requires zero escapes and zero watchdog clears. "
                       "Escape rate counts individual enemies, including split offspring.",
                       tables["missions"], [("mission", "Mission")] + common +
                       [("avg_earned", "Gold in"), ("avg_spent", "Spent"), ("avg_balance", "Left")]))
    grid = tables["coverage"]
    fields = [k for k in grid[0] if k != "strategy"]
    pages.append(table("coverage", "Clean wins by mission",
                       f"{scope}. A cell shows the percentage of sampled runs with no breaches or forced clears. "
                       "A dash means the matchup was absent. Sort a mission column to find its strongest defenses.",
                       grid, [("strategy", "Policy")] +
                       [(key, key.removeprefix("the_").replace("_", " ").title()) for key in fields]))
    rankings = sorted(tables["strategies"], key=lambda r: (-r["clean_pct"], r["leaks_per_run"]))
    pages.append(table("strategies", "Strategies",
                       "Includes hero-only controls. Ranked by clean win rate, then escapes per run. "
                       "Gold columns show averages. Each support replaces every third archer.",
                       rankings, [("strategy", "Policy")] + common +
                       [("leaks_per_run", "Escapes / run"), ("casts", "Casts"),
                        ("avg_earned", "Gold in"), ("avg_spent", "Spent"), ("avg_balance", "Left")]))
    if tables["comparisons"]:
        pages.append(table("comparisons", "Matched trials",
                           "Same mission, seed and terrain. Net wins include all pairs. Escape and damage comparisons "
                           "use pairs where both won, so an early death cannot improve a score. Positive savings "
                           "favor the tested policy. Skill trials use no towers.",
                           tables["comparisons"], [("strategy", "Policy"), ("control", "Control"),
                           ("pairs", "Pairs"), ("both_won", "Both won"), ("net_wins", "Net wins"),
                           ("avg_leaks_prevented", "Escapes saved"),
                           ("fewer", "Better"), ("tied", "Tied"), ("more", "Worse"),
                           ("net_clean", "Net clean wins"), ("avg_damage_prevented", "Damage saved")]))
    pages.append(table("enemies", "Enemy pressure",
                       f"{scope}. Counts pool all missions. Some bosses end a wave with other enemies still on the map.",
                       sorted(tables["enemies"], key=lambda r: -r["leak_pct"]),
                       [("enemy", "Enemy"), ("spawn", "Spawned"), ("leaks", "Escapes"), ("leak_pct", "Escape rate")]))
    pages.append(table("waves", "Wave pressure",
                       f"{scope}. Change is measured in percentage points against the previous wave for the same runs. "
                       "Timing is the median of each run’s 95th percentile headless step time in microseconds. "
                       "Worker load affects timing. It cannot predict rendered frame rates.",
                       sorted(waves, key=lambda r: r["delta_pp"] if r["delta_pp"] is not None else -101, reverse=True),
                       [("mission", "Mission"), ("wave", "Wave"), ("runs", "Trials"), ("leak_pct", "Escape rate"),
                        ("delta_pp", "Change (pp)"), ("boss_leaks", "Boss escapes"), ("avg_damage", "Hero damage"),
                        ("peak", "Peak alive"), ("median_p95_us", "P95 µs")]))
    nav = "".join(f'<a href="#{k}">{k.title()}</a>' for k, v in tables.items() if v)
    cards = [("Mission wins", f'{summary["wins"]} / {summary["runs"]}'),
             ("Clean wins", f'{summary["clean_pct"]:.1f}%'), ("Enemy escapes", f'{summary["leaks"]:,}'),
             ("Boss escapes", summary["boss_leaks"])]
    stats = "".join(f"<div><small>{k}</small><strong>{v}</strong></div>" for k, v in cards)
    return STYLE + f"""
<main><header><small>SANCTUARY DEFENDERS &nbsp; / &nbsp; COMBAT LAB</small>
<h1>Campaign playtest</h1>
<p>{len(rows):,} trials across {total:,} waves &nbsp; · &nbsp; Classic, tier 1 &nbsp; · &nbsp; Seeds {seeds}</p>
<nav>{nav}</nav></header>
<h2>{scope}</h2><div class="stats">{stats}</div>
<p>{summary['spawn']:,} spawned &nbsp; · &nbsp; {summary['kills']:,} confirmed kills &nbsp; · &nbsp;
{summary['other_removals']:,} left at cleanup or termination &nbsp; · &nbsp; {summary['forced']} watchdog clears</p>
<p>The hero stands 60% along the first route. The bot buys affordable towers near clusters of route tiles
and calls each wave early. These trials measure scripted play on sampled maps. They do not estimate player win rates.</p>
<p class="hint">Select any column heading to sort. The companion CSV files contain the full measurements.</p>
{''.join(pages)}</main>""" + SORT


STYLE = """<!doctype html><html lang="en"><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1"><title>Sanctuary Defenders · Campaign playtest</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#f5f4ef;color:#192e30;font:16px/1.5 system-ui,sans-serif}
main{width:min(1280px,94vw);margin:36px auto 100px}header{background:#14383b;color:#fff;padding:32px 4%;border-top:5px solid #ce923e}
h1,h2{font-family:Georgia,serif;font-weight:normal;line-height:1.08}h1{font-size:clamp(36px,6vw,64px);margin:16px 0}
h2{font-size:32px;margin:40px 0 12px}p{max-width:95ch;color:#45585b;margin:12px 0}header p,nav a{color:#e1ebe9}
nav{display:flex;flex-wrap:wrap;gap:10px 24px;margin-top:26px}a{text-underline-offset:5px}
small{font-size:12px;letter-spacing:.1em;text-transform:uppercase;font-weight:700}header small{color:#eec281}
.stats{display:grid;grid-template-columns:repeat(auto-fit,minmax(160px,1fr));gap:2px}
.stats div{padding:18px;background:white}strong{display:block;font-size:30px}.scroll{overflow:auto;max-height:70vh}
table{width:100%;border-spacing:0;background:#fff;font-size:14px;font-variant-numeric:tabular-nums}
th,td{text-align:right;white-space:nowrap;padding:10px 12px;border-bottom:1px solid #e2e7e3}
th{background:#21474b;color:white;position:sticky;top:0;z-index:1}td:first-child,th:first-child{text-align:left;font-weight:600}
td:first-child{position:sticky;left:0;background:white}th:first-child{left:0;z-index:2}
tr:hover td{background:#f2f5ea}button{font:inherit;cursor:pointer;background:none;color:inherit;border:0;padding:0}
.bar{display:inline-block;width:80px;background:linear-gradient(90deg,#e7c997 var(--p),transparent var(--p)) bottom left/100% 3px no-repeat;padding-bottom:4px}
.cell{border-radius:3px;display:block;text-align:center;padding:5px 6px}
.all{background:#c8e6d9;color:#104237}.none{background:#f4d9c7;color:#74371f}.some{background:#f4eabc;color:#554211}
#coverage td{padding:3px}#coverage td:first-child{padding-left:12px}
.hint{font-size:14px}th[aria-sort=ascending] button::after{content:" ↑"}th[aria-sort=descending] button::after{content:" ↓"}
@media print{.scroll{max-height:none;overflow:visible}table{font-size:9px}th,td{padding:3px;position:static;white-space:normal}nav,.hint{display:none}}
</style>"""

SORT = """<script>
for (const t of document.querySelectorAll("table")) {
  const body = t.tBodies[0];
  const headers = Array.from(t.querySelectorAll("th"));
  headers.forEach((h,i) => h.querySelector("button").onclick = () => {
    const asc = h.getAttribute("aria-sort") !== "ascending";
    headers.forEach(c => c.removeAttribute("aria-sort"));
    h.setAttribute("aria-sort",asc ? "ascending" : "descending");
    const val = r => r.cells[i].textContent.replace(/[,%]/g,"");
    const rows = Array.from(body.rows);
    rows.sort((a,b) => {
      const x=val(a),y=val(b);
      if(x==="–" || y==="–") return Number(x==="–")-Number(y==="–");
      return (asc?1:-1) * (isNaN(x)||isNaN(y) ? x.localeCompare(y) : Number(x)-Number(y));
    });
    body.append(...rows);
  });
}
</script></html>"""
