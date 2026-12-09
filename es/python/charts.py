"""Gráficos del proyecto: leen las tablas exportadas por run_all.py y guardan PNG.

Uso (desde la carpeta PROYECTO SQL, después de py python\\run_all.py):
    py python\\charts.py            -> gráficos en español en outputs/charts/es/
    py python\\charts.py --lang en  -> gráficos en inglés  en outputs/charts/en/
    py python\\charts.py --bare     -> sin título ni fuente, para diapositivas (outputs/charts/es_slides/)

Reglas de diseño (se aplican a todos los gráficos):
  * Amazon (el cliente) siempre en azul; el resto de empresas en gris. Así el ojo va al cliente
    y el color nunca es la única pista: cada serie lleva su nombre escrito.
  * Un solo eje Y por gráfico. Dos medidas distintas = dos paneles, nunca doble eje.
  * El título dice la conclusión, no el contenido ("Amazon vuelve a invertir más de lo que genera",
    no "Cobertura de caja"). Debajo, en gris, qué se mide; abajo, la fuente.
  * Rejilla suave, sin bordes superior y derecho, cifras solo donde hacen falta.
"""
import argparse
from pathlib import Path

import matplotlib

matplotlib.use("Agg")                      # sin ventana: solo guarda archivos
import matplotlib.pyplot as plt
import matplotlib.ticker as mtick
import pandas as pd

ROOT = Path(__file__).resolve().parents[1]

# ---------------------------------------------------------------- paleta
BLUE = "#257de0"        # Amazon / serie principal
BLUE_LIGHT = "#9dc8f7"  # segunda serie de Amazon (p. ej. parte arrendada)
ORANGE = "#f47230"      # segundo supuesto cuando hay dos (vida implícita frente a supuesto común)
GRAY = "#9c9c9c"        # empresas de comparación
GRAY_LIGHT = "#d9d9d9"
TEXT = "#191919"
TEXT_2 = "#666666"
GRID = "#ebebeb"

NAMES = {"AMZN": "Amazon", "MSFT": "Microsoft", "GOOGL": "Alphabet", "META": "Meta",
         "NVDA": "NVIDIA", "AAPL": "Apple"}

# ---------------------------------------------------------------- textos en dos idiomas
T = {
    "es": {
        "src_sec": "Fuente: SEC (10-K y 10-Q); cálculo propio, últimos 12 meses.",
        "src_seg": "Fuente: nota de segmentos de los 10-K de Amazon; cálculo propio.",
        "src_model": "Fuente: modelo por cohortes (Q09-Q14) con datos de la SEC.",
        "bn": "USD miles de millones.",
        "c1_t": "Amazon invierte un {q3} más de caja de la que genera; en 2022 frenó desde el 184 %",
        "c1_s": "Capex bruto / flujo de caja operativo, últimos 12 meses. Por encima de 100 % la inversión no se paga sola.",
        "c1_q3": "3T 2026 (a mano)",
        "c1_note": "2021-22: logística",
        "c1_note2": "2T 2026: AWS",
        "c2_t": "Amazon es la más expuesta en caja y en amortización; en retorno no es la peor",
        "c2_s": "Las tres alertas a 2T 2026 (caso principal: supuesto común, dejando de invertir hoy). Amazon es la primera del ranking en los 8 escenarios.",
        "c2_p": ["Cobertura de caja", "Muro de amortización", "Ventas nuevas por $ invertido"],
        "c2_px": ["capex / flujo operativo", "% del beneficio operativo (si para hoy)", "hace 2 años (más = mejor)"],
        "c3_t": "Cada dólar instalado en AWS vende la mitad que en 2021",
        "c3_s": "Izquierda: ventas de AWS / inmovilizado neto medio. Derecha: ventas nuevas del año / altas del año anterior.",
        "c3_p": ["Rotación del inmovilizado de AWS", "Ventas nuevas por $ invertido el año anterior"],
        "c4_t": "AWS ya no alquila su capacidad: casi todo pasa por el capex de caja",
        "c4_s": "Altas de inmovilizado de AWS, USD miles de millones. El capex de caja no recoge la parte arrendada.",
        "c4_l": ["Compra (en el capex de caja)", "Arrendamiento financiero (fuera del capex)"],
        "c4_pct": "% sobre cada barra = parte arrendada",
        "c5_t": "Recortar la inversión libera caja enseguida; cuánto baja el muro depende de la vida útil",
        "c5_s": "Subida de la amortización del año 2 en % del beneficio operativo, según el ritmo de inversión.",
        "c5_x": ["Parar", "-50 %", "-25 %", "Igual", "+25 %", "+50 %"],
        "c5_l": ["Supuesto común (1 + 6 años)", "Vida implícita de Amazon (8 años)"],
        "c5_cash": "caja liberada",
        "c6_t": "AWS crece un {ttm} y necesita un {lo}-{hi}; Amazon crece un {ttm_t} y, al ritmo actual, necesita un {lo_t}-{hi_t}",
        "c6_s": "Crecimiento anual de ventas necesario en 2 años para que el muro no baje el beneficio (rango según vida útil), por ritmo de inversión.\n+25 % ≈ el capex real de los 12 meses a 3T 2026 (215.200 M$); +50 % = extremo del rango (2027, «bastante más», sin cifra).",
        "c6_need": "Necesario",
        "c6_act": "Real 2025",
        "c6_ttm": "12 meses a 3T 2026",
        "c6_rows": ["Amazon total", "AWS (atribuido)"],
        "c6_pace": {"flat": "igual", "up_25pct": "+25 %", "up_50pct": "+50 %"},
        "c7_t": "La cifra de Burry solo encaja si todo el capex fueran servidores",
        "c7_s": "Amortización extra en 12 trimestres con 4 años en vez de 6, en % del beneficio operativo de 3 años. Las cuatro, con todo el capex: 182.000 M$\n(Burry, según la prensa: 176.000 M$ para cinco, Oracle incluida). Punto = servidores 42 % (inversión 2025); extremos = 32 % (stock) y 100 %.",
        "c7_total": "Las cuatro",
        "c8_t": "Amazon alargó la vida de sus servidores tres veces antes de acortarla en 2025",
        "c8_s": "Efecto declarado de cada cambio de vida útil en el beneficio operativo de ese año (+ = lo sube). 2022: efecto previsto, en un año de beneficio bajo.",
        "c8_l": ["% del beneficio de Amazon", "% del beneficio de AWS"],
        "a1_t": "Anexo: el crecimiento de NVIDIA va unos 3 trimestres por delante del capex (relación moderada)",
        "a1_s": "Correlación entre el crecimiento interanual de los ingresos de NVIDIA y el del capex de las cuatro, según el desfase.",
        "a1_x": "Desfase en trimestres (negativo = NVIDIA va por delante)",
        "pct_op": "% del beneficio operativo",
    },
    "en": {
        "src_sec": "Source: SEC (10-K and 10-Q); own calculation, trailing twelve months.",
        "src_seg": "Source: Amazon 10-K segment note; own calculation.",
        "src_model": "Source: cohort model (Q09-Q14) on SEC data.",
        "bn": "USD billions.",
        "c1_t": "Amazon invests {q3} more cash than it generates; in 2022 it braked from 184%",
        "c1_s": "Gross capex / operating cash flow, trailing twelve months. Above 100% the investment does not pay for itself.",
        "c1_q3": "Q3 2026 (by hand)",
        "c1_note": "2021-22: logistics",
        "c1_note2": "Q2 2026: AWS",
        "c2_t": "Amazon is the most exposed on cash and depreciation; on returns it is not the worst",
        "c2_s": "The three alerts at Q2 2026 (main case: common assumption, stopping investment today). Amazon tops the ranking in all 8 cases.",
        "c2_p": ["Cash coverage", "Depreciation wall", "New revenue per $ invested"],
        "c2_px": ["capex / operating cash flow", "% of operating income (if it stops today)", "2 years earlier (higher = better)"],
        "c3_t": "Each dollar installed in AWS now sells half of what it did in 2021",
        "c3_s": "Left: AWS sales / average net PP&E. Right: new sales of the year / additions of the prior year.",
        "c3_p": ["AWS fixed-asset turnover", "New sales per $ invested the year before"],
        "c4_t": "AWS no longer leases its capacity: almost all of it now goes through cash capex",
        "c4_s": "AWS property and equipment additions, USD billions. Cash capex does not capture the leased part.",
        "c4_l": ["Purchased (in cash capex)", "Finance lease (outside capex)"],
        "c4_pct": "% above each bar = leased share",
        "c5_t": "Cutting investment frees cash at once; how much the wall falls depends on useful life",
        "c5_s": "Increase in year-2 depreciation as % of operating income, by investment pace.",
        "c5_x": ["Stop", "-50%", "-25%", "Flat", "+25%", "+50%"],
        "c5_l": ["Common assumption (1 + 6 years)", "Amazon implied life (8 years)"],
        "c5_cash": "cash freed",
        "c6_t": "AWS grows {ttm} and needs {lo}-{hi}; Amazon as a whole grows {ttm_t} and, at the current pace, needs {lo_t}-{hi_t}",
        "c6_s": "Annual revenue growth needed over 2 years so the wall does not cut operating income (range by useful life), by investment pace.\n+25% ≈ actual capex in the 12 months to Q3 2026 (USD 215.2bn); +50% = top of the range (2027, “meaningfully more”, no figure).",
        "c6_need": "Needed",
        "c6_act": "Actual 2025",
        "c6_ttm": "12 months to Q3 2026",
        "c6_rows": ["Amazon total", "AWS (attributed)"],
        "c6_pace": {"flat": "flat", "up_25pct": "+25%", "up_50pct": "+50%"},
        "c7_t": "Burry's figure only fits if all capex were servers",
        "c7_s": "Extra depreciation over 12 quarters at 4 instead of 6 years, as % of 3-year operating income. All four, all capex: USD 182bn\n(Burry, as reported: USD 176bn for five including Oracle). Dot = servers 42% (2025 investment); ends = 32% (stock) and 100%.",
        "c7_total": "All four",
        "c8_t": "Amazon extended server lives three times before shortening them in 2025",
        "c8_s": "Declared effect of each useful-life change on that year's operating income (+ = raises it). 2022: forecast effect, in a low-profit year.",
        "c8_l": ["% of Amazon operating income", "% of AWS operating income"],
        "a1_t": "Annex: NVIDIA growth leads hyperscaler capex growth by about 3 quarters (moderate link)",
        "a1_s": "Correlation between NVIDIA year-on-year revenue growth and the four spenders' capex growth, by lag.",
        "a1_x": "Lag in quarters (negative = NVIDIA leads)",
        "pct_op": "% of operating income",
    },
}


LANG = "es"   # se fija en main(); decide coma o punto decimal
BARE = False  # --bare: sin título, subtítulo ni fuente (para diapositivas, donde los pone la diapositiva)


def num(v, d=2):
    """Número con decimales: coma en español (0,86), punto en inglés (0.86)."""
    txt = f"{v:.{d}f}"
    return txt.replace(".", ",") if LANG == "es" else txt


def pc(v, d=0, sign=False):
    """Porcentaje: '107 %' en español, '107%' en inglés."""
    if abs(v * 100) < 0.5 * 10 ** (-d):                   # evita "-0 %"
        v = 0.0
    txt = f"{v * 100:+.{d}f}" if sign else f"{v * 100:.{d}f}"
    if LANG == "es":
        return txt.replace(".", ",") + " %"
    return txt + "%"


def style(ax):
    """Aspecto común: sin bordes arriba/derecha, rejilla horizontal suave, textos grises."""
    for side in ("top", "right"):
        ax.spines[side].set_visible(False)
    for side in ("left", "bottom"):
        ax.spines[side].set_color(GRAY_LIGHT)
    ax.tick_params(colors=TEXT_2, labelsize=10, length=0)
    ax.yaxis.grid(True, color=GRID, linewidth=0.8)
    ax.set_axisbelow(True)


def new_fig(title, subtitle, ncols=1, height=5.6):
    """Figura ancha con título (la conclusión) y subtítulo (qué se mide)."""
    fig, axes = plt.subplots(1, ncols, figsize=(12, height), squeeze=False)
    if not BARE:
        fig.text(0.04, 0.965, title, fontsize=15, fontweight="bold", color=TEXT, va="top")
        fig.text(0.04, 0.905, subtitle, fontsize=10, color=TEXT_2, va="top", linespacing=1.4)
    for ax in axes[0]:
        style(ax)
    return fig, axes[0]


def save(fig, out, name, source, top=0.78, left=0.08):
    if BARE:
        top, bottom = (0.86 if top < 0.78 else 0.95), 0.1   # sitio solo para los títulos de panel
    else:
        fig.text(0.04, 0.02, source, fontsize=8.5, color=TEXT_2)
        bottom = 0.14
    fig.subplots_adjust(left=left, right=0.95, top=top, bottom=bottom, wspace=0.35)
    fig.savefig(out / f"{name}.png", dpi=200, facecolor="white")
    plt.close(fig)


def pct_axis(axis, decimals=0):
    axis.set_major_formatter(mtick.FuncFormatter(lambda v, _: pc(v, decimals)))


def num_axis(axis, d=1):
    axis.set_major_formatter(mtick.FuncFormatter(lambda v, _: num(v, d)))


def title(ax, text):
    ax.set_title(text, fontsize=11, color=TEXT, loc="left", fontweight="bold", pad=18)


# ---------------------------------------------------------------- gráficos
def c1_cash_coverage(tb, t, out):
    """Cobertura de caja (capex / flujo operativo) 2019-2026 de las cuatro que más gastan."""
    c = tb["mart_cash"]
    c = c[c.ticker.isin(["AMZN", "MSFT", "GOOGL", "META"])].copy()
    c["date"] = pd.to_datetime(c.cal_q)
    c = c[c.date >= "2019-01-01"]
    q3 = tb.get("ref_amzn_latest")                     # 3T 2026 a mano: capex bruto / flujo operativo
    q3cov = None
    if q3 is not None:
        r = q3[(q3.period_type == "ttm") & (q3.period_end == "2026-09-30")].set_index("metric").value_musd
        q3cov = float(r["capex_gross"]) / float(r["operating_cash_flow"])
    title_q3 = pc(q3cov - 1) if q3cov else pc(c[c.ticker == "AMZN"].cash_coverage.iloc[-1] - 1)
    fig, (ax,) = new_fig(t["c1_t"].format(q3=title_q3), t["c1_s"])
    for tk in ["MSFT", "GOOGL", "META", "AMZN"]:          # Amazon al final: se dibuja encima
        d = c[c.ticker == tk]
        main = tk == "AMZN"
        ax.plot(d.date, d.cash_coverage, color=BLUE if main else GRAY,
                linewidth=2.6 if main else 1.6, zorder=3 if main else 2)
    # nombres al final de cada línea, separados para que no se pisen
    lasts = c[c.date == c.date.max()].set_index("ticker").cash_coverage.sort_values()
    ypos, prev = {}, -1.0
    for tk, v in lasts.items():
        y = max(v, prev + 0.075)
        ypos[tk], prev = y, y
    for tk, y in ypos.items():
        main = tk == "AMZN"
        ax.text(c.date.max() + pd.Timedelta(days=45), y, NAMES[tk], color=TEXT if main else TEXT_2,
                fontsize=10, va="center", fontweight="bold" if main else "normal")
    ax.axhline(1.0, color=TEXT_2, linewidth=1, linestyle=(0, (4, 3)))
    ax.text(pd.Timestamp("2019-02-01"), 1.03, pc(1.0), color=TEXT_2, fontsize=9)
    a = c[c.ticker == "AMZN"].set_index("date").cash_coverage
    peak = a.idxmax()
    ax.annotate(f"{t['c1_note']}: {pc(a[peak])}", (peak, a[peak]), xytext=(0, 9),
                textcoords="offset points", ha="center", fontsize=9, color=TEXT_2)
    ax.annotate(f"{t['c1_note2']}: {pc(a.iloc[-1])}", (a.index[-1], a.iloc[-1]), xytext=(-14, 10),
                textcoords="offset points", ha="right", fontsize=9, color=TEXT)
    if q3cov:                                          # punto hueco: dato a mano, fuera del pipeline
        d3 = pd.Timestamp("2026-07-01")
        ax.plot([a.index[-1], d3], [a.iloc[-1], q3cov], color=BLUE, linewidth=1.6, linestyle=(0, (2, 2)))
        ax.scatter([d3], [q3cov], s=70, facecolor="white", edgecolor=BLUE, linewidth=2, zorder=5)
        ax.annotate(f"{t['c1_q3']}: {pc(q3cov)}", (d3, q3cov), xytext=(-8, 12),
                    textcoords="offset points", ha="right", fontsize=9, color=TEXT)
    pct_axis(ax.yaxis)
    ax.set_ylim(0, 2.0)
    ax.set_xlim(pd.Timestamp("2019-01-01"), c.date.max() + pd.Timedelta(days=360))
    save(fig, out, "01_cash_coverage", t["src_sec"])


def c2_scorecard(tb, t, out):
    """Las tres alertas a 2T 2026: una fila por empresa, un panel por alerta."""
    r = tb["mart_scorecard_robustness"]
    r = r[(r.scenario == "stop_today") & (r.life_case == "common_lag1y_6y")]   # caso principal (Q12)
    order = ["AMZN", "GOOGL", "META", "MSFT", "AAPL"]
    r = r.set_index("ticker").loc[order]
    cols = ["cash_coverage", "wall_pct_operating_income", "incr_rev_per_capex_lag8"]
    fig, axes = new_fig(t["c2_t"], t["c2_s"], ncols=3)
    ys = list(range(len(order)))[::-1]
    for ax, col, ttl, sub in zip(axes, cols, t["c2_p"], t["c2_px"]):
        raw = r[col].values
        is_ret = col == "incr_rev_per_capex_lag8"
        cap = 3.0 if is_ret else max(raw) * 1.3                        # Apple (6,7) se sale de escala: se recorta
        vals = [min(v, cap * 0.92) for v in raw]
        colors = [BLUE if tk == "AMZN" else GRAY for tk in order]
        ax.hlines(ys, 0, vals, color=colors, linewidth=2)
        ax.scatter(vals, ys, color=colors, s=70, zorder=3, edgecolor="white", linewidth=1.5)
        for yi, v, rv, tk in zip(ys, vals, raw, order):
            lab = num(rv, 2) if is_ret else pc(rv)
            if rv > v:
                lab += " →"
            ax.text(v + cap * 0.035, yi, lab, va="center", fontsize=9,
                    color=TEXT if tk == "AMZN" else TEXT_2)
        ax.set_yticks(ys)
        ax.set_yticklabels([NAMES[tk] for tk in order])
        title(ax, ttl)
        ax.text(0, 1.02, sub, transform=ax.transAxes, fontsize=8.5, color=TEXT_2)
        ax.yaxis.grid(False)
        ax.xaxis.grid(True, color=GRID)
        ax.set_xlim(0, cap)
        if is_ret:
            num_axis(ax.xaxis, 1)
        else:
            pct_axis(ax.xaxis)
    save(fig, out, "02_scorecard", t["src_sec"], top=0.74)


def c3_aws_return(tb, t, out):
    """AWS: rotación del inmovilizado y ventas nuevas por dólar invertido (dos paneles, no doble eje)."""
    a = tb["mart_aws_segments"]
    a = a[a.aws_asset_turnover.notna()]
    inc = tb["mart_aws_incremental_return"]
    inc = inc[inc.new_sales_per_capex_lag1.notna()]
    fig, (ax1, ax2) = new_fig(t["c3_t"], t["c3_s"], ncols=2)
    ax1.plot(a.year, a.aws_asset_turnover, color=BLUE, linewidth=2.6, marker="o", markersize=7,
             markeredgecolor="white", markeredgewidth=1.5)
    s = a.set_index("year").aws_asset_turnover
    for yr in (s.index.min(), 2021, s.index.max()):
        ax1.annotate(num(s[yr]), (yr, s[yr]), xytext=(0, 9), textcoords="offset points",
                     ha="center", fontsize=9, color=TEXT)
    ax1.set_ylim(0, 2)
    title(ax1, t["c3_p"][0])
    ax2.bar(inc.year, inc.new_sales_per_capex_lag1, color=BLUE, width=0.6)
    for yr, v in zip(inc.year, inc.new_sales_per_capex_lag1):
        ax2.text(yr, v + 0.025, num(v), ha="center", fontsize=9, color=TEXT)
    ax2.set_ylim(0, 1.2)
    num_axis(ax1.yaxis, 2)
    num_axis(ax2.yaxis, 1)
    title(ax2, t["c3_p"][1])
    for ax in (ax1, ax2):
        ax.set_xticks(range(2019, 2026))
    save(fig, out, "03_aws_return", t["src_seg"], top=0.74)


def c4_aws_leases(tb, t, out):
    """Altas de AWS: parte comprada frente a parte arrendada (las dos suman el total)."""
    a = tb["mart_amzn_finance_leases"]
    bought = (a.aws_additions - a.aws_fl_additions) / 1e3
    leased = a.aws_fl_additions / 1e3
    fig, (ax,) = new_fig(t["c4_t"], t["c4_s"])
    gap = 0.4                                                         # separación blanca entre las dos partes
    ax.bar(a.year, bought, color=BLUE, width=0.62, label=t["c4_l"][0])
    ax.bar(a.year, leased, bottom=bought + gap, color=BLUE_LIGHT, width=0.62, label=t["c4_l"][1])
    for yr, b, l, sh in zip(a.year, bought, leased, a.aws_fl_share_additions):
        ax.text(yr, b + l + gap + 1.5, pc(sh, 1 if sh < 0.05 else 0), ha="center", fontsize=9, color=TEXT_2)
    ax.set_xticks(a.year)
    ax.set_ylim(0, (bought + leased).max() * 1.15)
    ax.legend(frameon=False, loc="upper left", fontsize=9.5)
    ax.text(0.0, 0.78, t["c4_pct"], transform=ax.transAxes, fontsize=9, color=TEXT_2)
    save(fig, out, "04_aws_leases", t["src_seg"])


def c5_levers(tb, t, out):
    """Palanca del ritmo de inversión: muro (% beneficio) por ritmo, dos supuestos de vida."""
    lv = tb["mart_amzn_levers"]
    order = [p for p in ["stop", "cut_50pct", "cut_25pct", "flat", "up_25pct", "up_50pct"]
             if p in set(lv.pace_case)]                # +50 % solo si ya está en la tabla
    fig, (ax,) = new_fig(t["c5_t"], t["c5_s"])
    x = list(range(len(order)))
    series = {case: lv[lv.life_case == case].set_index("pace_case").loc[order].wall_pct_operating_income.values
              for case in ("common_lag1y_6y", "implied")}
    for case, color, lab in [("common_lag1y_6y", BLUE, t["c5_l"][0]), ("implied", ORANGE, t["c5_l"][1])]:
        other = series["implied" if case == "common_lag1y_6y" else "common_lag1y_6y"]
        ax.plot(x, series[case], color=color, linewidth=2.2, marker="o",
                markersize=8, markeredgecolor="white", markeredgewidth=1.5, label=lab)
        for xi, v, o in zip(x, series[case], other):
            dy = 9 if v >= o else -17                                  # la etiqueta va por fuera del par
            ax.annotate(pc(v), (xi, v), xytext=(0, dy), textcoords="offset points",
                        ha="center", fontsize=9, color=TEXT)
    d = lv[lv.life_case == "common_lag1y_6y"].set_index("pace_case").loc[order]
    ax.set_xticks(x)
    ax.set_xticklabels([f"{lab}\n{t['c5_cash']}: {v/1e9:+.0f}" for lab, v in zip(t["c5_x"][:len(order)], d.cash_freed_vs_flat)],
                       fontsize=9.5)
    ax.set_ylim(0, max(0.6, lv.wall_pct_operating_income.max() * 1.15))
    pct_axis(ax.yaxis)
    ax.set_ylabel(t["pct_op"], color=TEXT_2)
    ax.legend(frameon=False, loc="upper left", fontsize=9.5)
    save(fig, out, "05_levers", t["src_model"] + " " + t["bn"], top=0.8)


def c6_growth_needed(tb, t, out):
    """Crecimiento necesario por ritmo de inversión (rango entre las dos vidas) frente al real."""
    g = tb["mart_amzn_growth_needed"]
    if "growth_actual_ttm_q3_2026" not in g:          # tabla antigua (antes de la ejecución con el 3T)
        print("skip c6: run run_all.py first"); return
    paces = [p for p in ["flat", "up_25pct", "up_50pct"] if "pace_case" in g and p in set(g.pace_case)] or [None]
    aws = g[g.scope == "AWS attributed"]
    def ttm_of(scope):                                # growth over the 12 months to Q3 2026 (hand-entered)
        v = g[g.scope == scope].growth_actual_ttm_q3_2026.dropna()
        return float(v.iloc[0]) if len(v) else None
    ttm, ttm_t = ttm_of("AWS attributed"), ttm_of("Amazon total")
    rows = [(sc, p) for sc in ("Amazon total", "AWS attributed") for p in paces]
    lo_aws, hi_aws = aws.growth_needed_per_year.min(), aws.growth_needed_per_year.max()
    cur = g[(g.scope == "Amazon total") & (g.pace_case == "up_25pct")]    # current pace (+25 %)
    ttl = t["c6_t"].format(ttm=pc(ttm, 0) if ttm else "?", lo=pc(lo_aws, 0).rstrip(" %"), hi=pc(hi_aws, 0),
                           ttm_t=pc(ttm_t, 0) if ttm_t else "?",
                           lo_t=pc(cur.growth_needed_per_year.min(), 0).rstrip(" %"),
                           hi_t=pc(cur.growth_needed_per_year.max(), 0))
    fig, (ax,) = new_fig(ttl, t["c6_s"], height=5.6)
    labels = []
    n = len(rows)
    for k, (sc, p) in enumerate(rows):
        yi = n - 1 - k
        d = g[(g.scope == sc) & ((g.pace_case == p) if p else True)]
        lo, hi = d.growth_needed_per_year.min(), d.growth_needed_per_year.max()
        ax.hlines(yi, lo, hi, color=GRAY, linewidth=8, zorder=2)
        ax.text((lo + hi) / 2, yi + 0.2, f"{pc(lo, 1)} - {pc(hi, 1)}", fontsize=9, color=TEXT_2,
                ha="center", va="bottom", zorder=6,
                bbox=dict(facecolor="white", edgecolor="none", pad=1))
        name = t["c6_rows"][0 if sc == "Amazon total" else 1]
        labels.append(f"{name} · {t['c6_pace'][p]}" if p else name)
    ys_total = [n - 1 - k for k, (sc, _) in enumerate(rows) if sc == "Amazon total"]
    ys_aws = [n - 1 - k for k, (sc, _) in enumerate(rows) if sc == "AWS attributed"]
    act_t = g[g.scope == "Amazon total"].growth_actual_2025.iloc[0]
    act_a = aws.growth_actual_2025.iloc[0]
    for ys, act, lab, col in ((ys_total, act_t, t["c6_act"], BLUE), (ys_aws, act_a, t["c6_act"], BLUE)):
        ax.vlines(act, min(ys) - 0.35, max(ys) + 0.35, color=col, linewidth=2, zorder=3)
        ax.text(act, min(ys) - 0.42, f"{lab}: {pc(act, 1)}", fontsize=9, color=TEXT, ha="center", va="top",
                zorder=6, bbox=dict(facecolor="white", edgecolor="none", pad=1))
    for ys, v in ((ys_total, ttm_t), (ys_aws, ttm)):
        if v:
            ax.vlines(v, min(ys) - 0.35, max(ys) + 0.35, color=ORANGE, linewidth=2)
            ax.text(v, max(ys) + 0.62, f"{t['c6_ttm']}: {pc(v, 1)}", fontsize=9, color=TEXT, ha="center",
                    va="bottom", zorder=6, bbox=dict(facecolor="white", edgecolor="none", pad=1))
    ax.set_yticks([n - 1 - k for k in range(n)])
    ax.set_yticklabels(labels)
    ax.set_ylim(-1.0, n + 0.15)
    xmax = max(g.growth_needed_per_year.max(), ttm or 0) + 0.08
    ax.set_xlim(0, xmax)
    pct_axis(ax.xaxis)
    ax.yaxis.grid(False)
    ax.xaxis.grid(True, color=GRID)
    save(fig, out, "06_growth_needed", t["src_model"], top=0.74, left=0.2)


def c7_burry(tb, t, out):
    """Prueba de Burry: rango por peso de servidores, por empresa y total."""
    b = tb["mart_burry_test"]
    order = ["TOTAL 4", "AMZN", "META", "GOOGL", "MSFT"]
    fig, (ax,) = new_fig(t["c7_t"], t["c7_s"], height=5.2)
    for yi, tk in enumerate(order[::-1]):
        d = b[b.ticker == tk].set_index("share_case")
        lo = d.loc["share_stock_2025", "pct_opinc_3y"]
        mid = d.loc["share_flow_2025", "pct_opinc_3y"]
        hi = d.loc["all_capex", "pct_opinc_3y"]
        main = tk == "AMZN"
        col = BLUE if main else GRAY
        ax.hlines(yi, lo, hi, color=col, linewidth=2.5)
        ax.scatter([lo, hi], [yi, yi], color=col, marker="|", s=160, linewidth=2.5)
        ax.scatter([mid], [yi], color=col, s=85, zorder=3, edgecolor="white", linewidth=1.5)
        ax.text(hi + 0.005, yi, f"{pc(lo, 1)} / {pc(mid, 1)} / {pc(hi, 1)}", va="center", fontsize=9,
                color=TEXT if main else TEXT_2)
    ax.set_yticks(range(len(order)))
    ax.set_yticklabels([t["c7_total"] if tk == "TOTAL 4" else NAMES[tk] for tk in order[::-1]])
    pct_axis(ax.xaxis)
    ax.set_xlim(0, 0.26)
    ax.yaxis.grid(False)
    ax.xaxis.grid(True, color=GRID)
    ax.set_xlabel(t["pct_op"], color=TEXT_2)
    save(fig, out, "07_burry_range", t["src_model"], top=0.74)


def c8_life_changes(tb, t, out):
    """Historia de vida útil de Amazon: efecto declarado en % del beneficio, barras sobre cero."""
    lc = tb["mart_amzn_life_changes"]
    yrs = pd.to_datetime(lc.effective_date).dt.year
    fig, (ax,) = new_fig(t["c8_t"], t["c8_s"])
    w = 0.36
    x = list(range(len(lc)))
    ax.bar([i - w / 2 - 0.015 for i in x], lc.pct_of_total_opinc, width=w, color=BLUE, label=t["c8_l"][0])
    ax.bar([i + w / 2 + 0.015 for i in x], lc.pct_of_aws_opinc, width=w, color=BLUE_LIGHT, label=t["c8_l"][1])
    for i, (a, s) in enumerate(zip(lc.pct_of_total_opinc, lc.pct_of_aws_opinc)):
        for xx, v in ((i - w / 2 - 0.015, a), (i + w / 2 + 0.015, s)):
            ax.text(xx, v + (0.006 if v >= 0 else -0.006), pc(v, 1, sign=True), ha="center",
                    va="bottom" if v >= 0 else "top", fontsize=9, color=TEXT)
    ax.axhline(0, color=TEXT_2, linewidth=0.8)
    ax.set_xticks(x)
    ax.set_xticklabels([f"{y}\n{o} → {n}" for y, o, n in zip(yrs, lc.old_life_years, lc.new_life_years)])
    ax.set_ylim(-0.06, 0.3)
    pct_axis(ax.yaxis)
    ax.legend(frameon=False, loc="upper right", fontsize=9.5)
    save(fig, out, "08_life_changes", t["src_seg"])


def a1_nvidia(tb, t, out):
    """Anexo: correlación de crecimientos NVIDIA frente a capex, por desfase (barras sobre cero)."""
    m = tb["mart_nvda_mirror"]
    fig, (ax,) = new_fig(t["a1_t"], t["a1_s"], height=4.8)
    best = m.corr_growth.idxmax()
    ax.bar(m.lag_q, m.corr_growth, color=[BLUE if i == best else GRAY for i in m.index], width=0.6)
    for lq, v in zip(m.lag_q, m.corr_growth):
        ax.text(lq, v + (0.02 if v >= 0 else -0.02), num(v), ha="center",
                va="bottom" if v >= 0 else "top", fontsize=9, color=TEXT)
    ax.axhline(0, color=TEXT_2, linewidth=0.8)
    ax.set_xticks(m.lag_q)
    ax.set_xlabel(t["a1_x"], color=TEXT_2)
    ax.set_ylim(-0.6, 0.7)
    num_axis(ax.yaxis, 1)
    save(fig, out, "A1_nvidia_lead", t["src_sec"])


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--lang", choices=["es", "en"], default="es")
    p.add_argument("--tables", default=str(ROOT / "outputs" / "tables"))
    p.add_argument("--out", default=None)
    p.add_argument("--bare", action="store_true", help="sin título ni fuente, para diapositivas")
    args = p.parse_args()
    global LANG, BARE
    LANG, BARE = args.lang, args.bare
    t = T[args.lang]
    out = Path(args.out) if args.out else ROOT / "outputs" / "charts" / (args.lang + ("_slides" if args.bare else ""))
    out.mkdir(parents=True, exist_ok=True)
    names = ["mart_cash", "mart_scorecard_robustness", "mart_aws_segments", "mart_aws_incremental_return",
             "mart_amzn_finance_leases", "mart_amzn_levers", "mart_amzn_growth_needed", "mart_burry_test",
             "mart_amzn_life_changes", "mart_nvda_mirror"]
    # keep_default_na=False: el segmento "NA" (Norteamérica) no debe leerse como vacío
    tb = {n: pd.read_csv(Path(args.tables) / f"{n}.csv", keep_default_na=False, na_values=[""])
          for n in names}
    ref = ROOT / "data" / "ref" / "ref_amzn_latest.csv"            # 3T 2026 a mano (fuera del pipeline)
    if ref.exists():
        tb["ref_amzn_latest"] = pd.read_csv(ref, keep_default_na=False, na_values=[""])
    for f in (c1_cash_coverage, c2_scorecard, c3_aws_return, c4_aws_leases, c5_levers,
              c6_growth_needed, c7_burry, c8_life_changes, a1_nvidia):
        f(tb, t, out)
        print("ok  ", f.__name__)
    print(f"charts saved to {out}")


if __name__ == "__main__":
    main()
