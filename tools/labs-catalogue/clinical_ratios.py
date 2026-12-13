"""The computed clinical ratios and the explanation each one shows when tapped.

The six ratios below come from the Bloodwork prompt of Dec 2026. `corrected-calcium` and `t-e2` already exist in the
Meridian vault, so their bands and formulas stay the vault's and only the explanation is attached. The other ten ratios the
app computes (HOMA-IR, TG:HDL, AST:ALT, BUN:Creatinine, NLR, MLR, TSAT, Mentzer, Free T3:rT3, Non-HDL) get their explanation
worked out from the vault text already in the catalogue (see `derive_ratio_info`).
"""

import re

EXPLAINED_EXISTING_RATIOS = ["homa-ir", "tg-hdl", "ast-alt", "bun-creatinine", "nlr", "mlr", "tsat", "mentzer", "ft3-rt3", "non-hdl"]

# Ratios the vault already defines: only ratioInfo is attached (bands, formula and units stay the vault's).
VAULT_RATIOS = [
    {
        "id": "corrected-calcium",
        "name": "Albumin-Corrected Calcium",
        "formula": "Measured Calcium (mg/dL) + 0.8 × (4.0 − Serum Albumin [g/dL])",
        "summary": "Calcium adjusted for the albumin that carries part of it, so low albumin does not fake a low calcium.",
        "whatItMeasures": "Adjusts total serum calcium for circulating albumin (~40% of blood calcium is protein-bound), revealing true biologically active calcium availability.",
        "highInterpretation": "Above the optimal band (over 10.0 mg/dL): true hypercalcemia. Evaluate PTH, vitamin D excess, dehydration or hyperparathyroidism.",
        "lowInterpretation": "Below the optimal band (under 9.0 mg/dL): true hypocalcemia. Evaluate vitamin D deficiency, low magnesium, low PTH or inadequate dietary calcium.",
        "assayAndContextCaveats": "Prevents false-low calcium alarms when albumin is low (inflammation, liver/kidney stress) and prevents missed hypercalcemia when albumin is low.",
    },
    {
        "id": "t-e2",
        "name": "Testosterone : Estradiol Ratio (T:E2)",
        "formula": "Total Testosterone (ng/dL) / Estradiol (pg/mL)",
        "summary": "How much estradiol your body makes from the testosterone it has, in men.",
        "whatItMeasures": "Evaluates aromatization balance between total androgen output and circulating estradiol in men.",
        "highInterpretation": "Above the optimal band (over 30, clearly high over 40): relative estrogen deficiency / low aromatization, associated with low libido, joint and tendon stiffness, unfavorable lipid shifts and mood flatness.",
        "lowInterpretation": "Below the optimal band (under 20, clearly low under 15): relative estrogen excess / high aromatization, associated with visceral adiposity, high insulin, alcohol intake or excess aromatase activity.",
        "assayAndContextCaveats": "Only valid when Estradiol is measured by sensitive LC-MS/MS in men; standard ECLIA immunoassays overestimate low male E2 and distort this ratio.",
    },
]

# Ratios the Bloodwork prompt adds. `expr` reads each input in the unit named in `inputs` (the app converts first).
NEW_RATIOS = [
    {
        "id": "free-androgen-index",
        "name": "Free Androgen Index (FAI)",
        "aliases": ["FAI"],
        "chapter": "Sex Hormones",
        "formula": "(Total Testosterone [nmol/L] / SHBG [nmol/L]) × 100, with Total Testosterone converted from ng/dL to nmol/L (× 0.0347)",
        "expr": "{total-testosterone} * 0.0347 / {shbg} * 100",
        "inputs": {"total-testosterone": "ng/dL", "shbg": "nmol/L"},
        "bands": [
            {"label": "Optimal (male)", "kind": "optimal", "low": 35, "high": 90, "sex": "male"},
            {"label": "Optimal (female)", "kind": "optimal", "low": 0.5, "high": 5.0, "sex": "female"},
        ],
        "optimalBand": "35 – 90 (male) | 0.5 – 5.0 (female)",
        "summary": "An estimate of how much testosterone is free to act, given how much SHBG is holding on to it.",
        "whatItMeasures": "Estimates bioavailable androgen activity relative to sex hormone-binding globulin (SHBG) binding capacity.",
        "highInterpretation": "High unbound androgen fraction; in women, strongly points toward PCOS or insulin-driven SHBG suppression.",
        "lowInterpretation": "Reduced bioavailable androgen signaling; either low testosterone production or elevated SHBG binding (hyperthyroidism, liver changes, prolonged caloric deficit).",
        "assayAndContextCaveats": "Less accurate when SHBG is extremely low (< 15 nmol/L) or extremely high; always interpret alongside direct Free Testosterone (Equilibrium Dialysis) and LH/FSH.",
    },
    {
        "id": "lh-fsh",
        "name": "LH : FSH Ratio",
        "aliases": ["LH/FSH"],
        "chapter": "Sex Hormones",
        "formula": "LH (mIU/mL) / FSH (mIU/mL)",
        "expr": "{lh} / {fsh}",
        "inputs": {"lh": "mIU/mL", "fsh": "mIU/mL"},
        "bands": [{"label": "Optimal (male and female follicular phase)", "kind": "optimal", "low": 0.5, "high": 2.0, "sex": "any"}],
        "optimalBand": "0.5 – 2.0 (male and female follicular phase)",
        "summary": "The balance between the two pituitary signals that drive the testes or ovaries.",
        "whatItMeasures": "Evaluates pituitary gonadotropin balance driving testicular/ovarian steroidogenesis and gametogenesis.",
        "highInterpretation": "High (over 2.0 – 2.5): in women (outside the mid-cycle surge), the classic neuroendocrine signature of PCOS; in men, can reflect compensated Leydig cell stress.",
        "lowInterpretation": "Low (under 0.5): relative LH suppression or isolated FSH elevation (for example impaired spermatogenesis or diminished ovarian reserve).",
        "assayAndContextCaveats": "In premenopausal women this must be drawn on cycle day 2 – 5 (early follicular phase); mid-cycle ovulatory LH surges naturally push this ratio above 3.0.",
    },
    {
        "id": "quicki",
        "name": "Quantitative Insulin Sensitivity Check Index (QUICKI)",
        "aliases": ["QUICKI"],
        "chapter": "Metabolic",
        "formula": "1 / (log10(Fasting Insulin [uIU/mL]) + log10(Fasting Glucose [mg/dL]))",
        "expr": "1 / (log10({fasting-insulin}) + log10({glucose}))",
        "inputs": {"fasting-insulin": "µIU/mL", "glucose": "mg/dL"},
        "bands": [
            {"label": "Optimal", "kind": "optimal", "low": 0.34, "high": 0.45, "sex": "any"},
            {"label": "Early / moderate insulin resistance", "kind": "watch", "low": 0.30, "high": 0.34, "sex": "any",
             "highInclusive": False, "meaning": "0.30 – 0.33: early to moderate insulin resistance."},
            {"label": "Established insulin resistance", "kind": "low", "low": None, "high": 0.30, "sex": "any",
             "highInclusive": False, "meaning": "Below 0.30: established insulin resistance."},
        ],
        "optimalBand": "0.34 – 0.45 (higher = more insulin-sensitive)",
        "summary": "A second insulin-sensitivity score from fasting insulin and glucose; higher means more sensitive.",
        "whatItMeasures": "Logarithmic inverse insulin-sensitivity index that complements HOMA-IR with higher resolution at the lean, insulin-sensitive end of the spectrum.",
        "highInterpretation": "High (over 0.45): very high insulin sensitivity, common in endurance athletes or low-insulin states.",
        "lowInterpretation": "Low (under 0.34): progressive insulin resistance (0.30 – 0.33 early/moderate; under 0.30 established).",
        "assayAndContextCaveats": "Requires a strict 8 – 12 hour fast; acute morning stress or cortisol spikes can transiently raise fasting glucose and depress QUICKI.",
    },
    {
        "id": "sodium-potassium",
        "name": "Sodium : Potassium Ratio (Na:K)",
        "aliases": ["Na:K"],
        "chapter": "Kidney & Electrolytes",
        "formula": "Serum Sodium (mmol/L) / Serum Potassium (mmol/L)",
        "expr": "{sodium} / {potassium}",
        "inputs": {"sodium": "mmol/L", "potassium": "mmol/L"},
        "bands": [{"label": "Optimal", "kind": "optimal", "low": 28, "high": 33, "sex": "any"}],
        "optimalBand": "28 – 33",
        "summary": "How sodium and potassium sit against each other in the blood, a hint of aldosterone and kidney balance.",
        "whatItMeasures": "Reflects extracellular electrolyte equilibrium and mineralocorticoid (aldosterone) / renal tubular balance.",
        "highInterpretation": "High (over 33): relative potassium depletion or sodium/aldosterone excess. Evaluate low dietary potassium, diuretics, magnesium deficiency, or primary aldosteronism (especially if hypertensive).",
        "lowInterpretation": "Low (under 28): relative potassium elevation or sodium dilution. Rule out specimen hemolysis first, then evaluate adrenal insufficiency (low aldosterone), kidney clearance, or ACEi/ARB/spironolactone effects.",
        "assayAndContextCaveats": "Any in vitro red-cell hemolysis during venipuncture artificially raises potassium and falsely depresses Na:K.",
    },
]


def _input_ids(marker):
    return list(((marker.get("formula") or {}).get("inputs") or {}).keys())


def formula_text(expr, by_id):
    """The formula as a person would write it: marker names for {ids}, × and ÷ for * and /."""
    text = re.sub(r"\{([^}]+)\}", lambda m: (by_id.get(m.group(1)) or {}).get("name") or m.group(1), expr)
    return text.replace("*", "×").replace("/", "÷").strip()


def _number(value):
    if value == int(value) and abs(value) >= 10:
        return str(int(value))
    text = f"{value:.2f}".rstrip("0")
    return text + "0" if text.endswith(".") else text


def _band_text(band):
    low, high = band.get("low"), band.get("high")
    unit = f" {band['unit']}" if band.get("unit") and band["unit"] != "ratio" else ""
    if low is not None and high is not None:
        return f"{_number(low)} – {_number(high)}{unit}"
    if high is not None:
        return f"below {_number(high)}{unit}"
    if low is not None:
        return f"above {_number(low)}{unit}"
    return ""


def optimal_band_text(marker):
    """Every optimal band the vault gives, with the sex it is for when it differs."""
    parts = []
    for band in marker.get("bands") or []:
        if band.get("kind") != "optimal" or band.get("condition"):
            continue
        text = _band_text(band)
        if not text:
            continue
        sex = band.get("sex")
        entry = f"{text} ({sex})" if sex in ("male", "female") else text
        if entry not in parts:
            parts.append(entry)
    return " | ".join(parts)


def _optimal_limits(marker):
    optimal = [b for b in (marker.get("bands") or []) if b.get("kind") == "optimal" and not b.get("condition")]
    lows = [b["low"] for b in optimal if b.get("low") is not None]
    highs = [b["high"] for b in optimal if b.get("high") is not None]
    return (min(lows) if lows else None), (max(highs) if highs else None)


def _side_of(band, optimal_low, optimal_high):
    """'high' or 'low' for a non-optimal band, by where its numbers sit against the optimal band; None when it cannot be told."""
    kind, low, high = band.get("kind"), band.get("low"), band.get("high")
    if kind == "high":
        return "high"
    if kind == "low":
        return "low"
    if kind not in ("watch", "flag"):
        return None
    if low is not None and optimal_high is not None and low >= optimal_high:
        return "high"
    if high is not None and optimal_low is not None and high <= optimal_low:
        return "low"
    if low is None and high is not None:
        return "low"
    if high is None and low is not None:
        return "high"
    return None


def _side_text(marker, side):
    optimal_low, optimal_high = _optimal_limits(marker)
    parts = []
    for band in marker.get("bands") or []:
        if band.get("condition") or _side_of(band, optimal_low, optimal_high) != side:
            continue
        meaning = (band.get("meaning") or "").strip()
        entry = f"{band.get('label', '').strip()} ({_band_text(band)})" + (f": {meaning}" if meaning else "")
        if entry not in parts and band.get("label", "") not in [p.split(" (")[0] for p in parts]:
            parts.append(entry)
    if parts:
        return " ".join(p if p.endswith((".", '"')) else p + "." for p in parts[:4])
    optimal = optimal_band_text(marker)
    limit = optimal_high if side == "high" else optimal_low
    if optimal and limit is not None:
        return f"{'Above' if side == 'high' else 'Below'} the optimal band ({optimal})."
    return f"The vault gives no {side} limit for this ratio; read the value against the bands shown below."


def _first_sentence(text):
    first = re.split(r'(?<=\.)\s+(?=[A-Z"])', text.strip())[0]
    return first if first.endswith((".", '."', '".')) else first + "."


def derive_ratio_info(marker, by_id):
    """Explanation for a ratio the vault already defines, built only from the vault's own fields for that marker."""
    what = (marker.get("what") or "").strip()
    caveats = [t for t in (marker.get("howTested") or [])]
    caveats += [o.get("text", "") for o in (marker.get("other") or []) if not o.get("tag")]
    return {
        "name": marker.get("name", marker["id"]),
        "formula": formula_text(marker["formula"]["expr"], by_id),
        "requiredMarkers": _input_ids(marker),
        "optimalBand": optimal_band_text(marker) or "No optimal band in the vault",
        "summary": _first_sentence(what) if what else f"{marker.get('name', marker['id'])} worked out from other results on the same draw.",
        "whatItMeasures": what or f"{marker.get('name', marker['id'])}, calculated from {', '.join(_input_ids(marker))}.",
        "highInterpretation": _side_text(marker, "high"),
        "lowInterpretation": _side_text(marker, "low"),
        "assayAndContextCaveats": " ".join(c for c in caveats if c) or "Calculated from results on the same draw; read it with the inputs' own caveats.",
    }


def ratio_info_for(entry, marker, by_id):
    return {
        "name": entry["name"],
        "formula": entry["formula"],
        "requiredMarkers": _input_ids(marker),
        "optimalBand": entry.get("optimalBand") or optimal_band_text(marker),
        "summary": entry["summary"],
        "whatItMeasures": entry["whatItMeasures"],
        "highInterpretation": entry["highInterpretation"],
        "lowInterpretation": entry["lowInterpretation"],
        "assayAndContextCaveats": entry["assayAndContextCaveats"],
    }


def apply_clinical_ratios(by_id, ordered_ids):
    """Adds the new ratio markers and attaches ratioInfo to every ratio the app explains."""
    missing = []
    for entry in NEW_RATIOS:
        inputs = entry["inputs"]
        absent = [i for i in inputs if i not in by_id]
        if len(absent) == len(inputs):
            continue
        if absent:
            missing += [f"{entry['id']} needs {', '.join(absent)}"]
            continue
        marker = by_id.get(entry["id"])
        if marker is None:
            marker = {"id": entry["id"], "name": entry["name"], "aliases": list(entry.get("aliases") or []),
                      "chapter": entry["chapter"], "lesson": "Ratio set (Bloodwork prompt, Dec 2026)", "units": [],
                      "needsLabRange": False, "computed": True}
            by_id[entry["id"]] = marker
            ordered_ids.append(entry["id"])
        marker["what"] = entry["whatItMeasures"]
        marker["howTested"] = [f"Calculated, not drawn: {entry['formula']}, on the same draw."]
        marker["bands"] = [{"unit": None, **band} for band in entry["bands"]]
        marker["links"] = {"markers": list(inputs)}
        marker["formula"] = {"expr": entry["expr"], "inputs": dict(inputs), "source": "Bloodwork prompt, Dec 2026"}
        marker["ratioInfo"] = ratio_info_for(entry, marker, by_id)
    if missing:
        raise ValueError("clinical ratios cannot be built: " + "; ".join(missing))

    for entry in VAULT_RATIOS:
        marker = by_id.get(entry["id"])
        if marker and marker.get("formula"):
            marker["ratioInfo"] = ratio_info_for(entry, marker, by_id)
    for ratio_id in EXPLAINED_EXISTING_RATIOS:
        marker = by_id.get(ratio_id)
        if marker and marker.get("formula"):
            marker["ratioInfo"] = derive_ratio_info(marker, by_id)
