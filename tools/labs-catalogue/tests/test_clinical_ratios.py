import json
import os
import re
import sys

import pytest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
from compile_clinical_rules import compile_catalogue  # noqa: E402

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
VAULT = os.path.join(REPO, "docs", "Meridian Files")
INFO_FIELDS = ["name", "formula", "requiredMarkers", "optimalBand", "summary", "whatItMeasures",
               "highInterpretation", "lowInterpretation", "assayAndContextCaveats"]
NEW_RATIOS = ["free-androgen-index", "lh-fsh", "quicki", "sodium-potassium"]
EXISTING_RATIOS = ["corrected-calcium", "t-e2", "homa-ir", "tg-hdl", "ast-alt", "bun-creatinine", "nlr", "mlr", "tsat",
                   "mentzer", "ft3-rt3", "non-hdl"]


def _unit_marker(marker_id, unit, name=None):
    return {"id": marker_id, "name": name or marker_id, "lesson": "99.00.01", "units": [{"unit": unit, "default": True}], "bands": []}


def _computed(marker_id, expr, inputs, bands=None):
    return {"id": marker_id, "name": marker_id, "lesson": "99.00.02", "computed": True, "units": [],
            "what": "Fixture ratio.", "howTested": ["Calculated on the same draw."], "bands": bands or [],
            "formula": {"expr": expr, "inputs": inputs}}


def _compile():
    base = {"markers": [
        _unit_marker("total-testosterone", "ng/dL"), _unit_marker("shbg", "nmol/L"), _unit_marker("estradiol", "pg/mL"),
        _unit_marker("lh", "mIU/mL"), _unit_marker("fsh", "mIU/mL"), _unit_marker("fasting-insulin", "µIU/mL"),
        _unit_marker("glucose", "mg/dL"), _unit_marker("sodium", "mmol/L"), _unit_marker("potassium", "mmol/L"),
        _unit_marker("calcium", "mg/dL"), _unit_marker("albumin", "g/dL"),
        _computed("corrected-calcium", "{calcium} + 0.8 * (4 - {albumin})", {"calcium": "mg/dL", "albumin": "g/dL"},
                  [{"label": "Functional / optimal", "kind": "optimal", "low": 9.0, "high": 10.0, "unit": "mg/dL", "sex": "any"}]),
        _computed("t-e2", "{total-testosterone} / {estradiol}", {"total-testosterone": "ng/dL", "estradiol": "pg/mL"},
                  [{"label": "Optimal", "kind": "optimal", "low": 20, "high": 30, "unit": None, "sex": "male"}]),
    ], "panels": [], "prep": [], "patterns": [], "genes": [], "geneticsGuide": []}
    return compile_catalogue(base, {}, {"baseline_recommended_panels": {}}, [], [])


def _by_id(out):
    return {m["id"]: m for m in out["markers"]}


def test_all_new_ratios_compile_with_complete_explanatory_metadata():
    markers = _by_id(_compile())

    for ratio_id in NEW_RATIOS + ["corrected-calcium", "t-e2"]:
        info = markers[ratio_id]["ratioInfo"]
        for field in INFO_FIELDS:
            assert info[field], f"{ratio_id}.{field} is empty"
        assert markers[ratio_id]["computed"] is True


def test_every_required_marker_is_a_real_marker_and_a_formula_input():
    markers = _by_id(_compile())

    for ratio_id in NEW_RATIOS + ["corrected-calcium", "t-e2"]:
        info = markers[ratio_id]["ratioInfo"]
        assert set(info["requiredMarkers"]) == set(markers[ratio_id]["formula"]["inputs"]), ratio_id
        assert all(m in markers for m in info["requiredMarkers"]), ratio_id


def test_free_androgen_index_converts_testosterone_from_ng_dl_to_nmol_l():
    fai = _by_id(_compile())["free-androgen-index"]
    expr = fai["formula"]["expr"]

    assert fai["formula"]["inputs"] == {"total-testosterone": "ng/dL", "shbg": "nmol/L"}
    assert "0.0347" in expr
    value = eval(re.sub(r"\{([^}]+)\}", lambda m: {"total-testosterone": "600", "shbg": "30"}[m.group(1)], expr))
    assert value == pytest.approx(600 * 0.0347 / 30 * 100)


def test_new_ratios_carry_the_prompts_optimal_bands_and_formulas():
    markers = _by_id(_compile())

    def optimal(ratio_id, sex="any"):
        return [(b["low"], b["high"]) for b in markers[ratio_id]["bands"] if b["kind"] == "optimal" and b.get("sex", "any") == sex]

    assert optimal("free-androgen-index", "male") == [(35, 90)]
    assert optimal("free-androgen-index", "female") == [(0.5, 5.0)]
    assert optimal("lh-fsh") == [(0.5, 2.0)]
    assert optimal("quicki") == [(0.34, 0.45)]
    assert optimal("sodium-potassium") == [(28, 33)]
    assert markers["quicki"]["formula"]["expr"] == "1 / (log10({fasting-insulin}) + log10({glucose}))"
    assert markers["lh-fsh"]["formula"]["expr"] == "{lh} / {fsh}"
    assert markers["sodium-potassium"]["formula"]["expr"] == "{sodium} / {potassium}"


def test_the_two_ratios_the_vault_already_defines_keep_the_vaults_bands():
    markers = _by_id(_compile())

    assert [(b["low"], b["high"]) for b in markers["corrected-calcium"]["bands"] if b["kind"] == "optimal"] == [(9.0, 10.0)]
    assert [(b["low"], b["high"]) for b in markers["t-e2"]["bands"] if b["kind"] == "optimal"] == [(20, 30)]
    assert "9.0" in markers["corrected-calcium"]["ratioInfo"]["optimalBand"]
    assert "20" in markers["t-e2"]["ratioInfo"]["optimalBand"]


def test_a_ratio_whose_inputs_are_missing_from_the_catalogue_stops_the_build():
    base = {"markers": [_unit_marker("sodium", "mmol/L")], "panels": [], "prep": [], "patterns": [], "genes": [], "geneticsGuide": []}

    with pytest.raises(ValueError, match="potassium"):
        compile_catalogue(base, {}, {"baseline_recommended_panels": {}}, [], [])


@pytest.mark.skipif(not os.path.isdir(VAULT) or not os.path.exists(os.path.join(REPO, "output", "labs-catalogue.json")),
                    reason="the Meridian files and the built catalogue are private")
def test_the_real_catalogue_gives_every_ratio_full_metadata():
    def load(path):
        with open(path, encoding="utf-8") as f:
            return json.load(f)

    out = compile_catalogue(load(os.path.join(REPO, "output", "labs-catalogue.json")),
                            load(os.path.join(VAULT, "global_protocols.json")),
                            load(os.path.join(VAULT, "baseline_recommended_panels.json")),
                            load(os.path.join(VAULT, "markers.json")), load(os.path.join(VAULT, "patterns.json")),
                            load(os.path.join(VAULT, "genetics.json")))
    markers = _by_id(out)

    for ratio_id in NEW_RATIOS + EXISTING_RATIOS:
        info = markers[ratio_id]["ratioInfo"]
        for field in INFO_FIELDS:
            assert info[field], f"{ratio_id}.{field} is empty"
        assert all(m in markers for m in info["requiredMarkers"]), ratio_id
