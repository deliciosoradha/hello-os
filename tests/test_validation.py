import json, pathlib
import pandas as pd
ROOT=pathlib.Path(__file__).parents[1]
def test_metrics():
    df=pd.read_csv(ROOT/"data/metrics.csv")
    gt=df[(df.design=="hello_soc")&(df.pdk=="GT2N")].iloc[0]
    assert abs(gt.fmax_ghz-3.066)<0.01 and gt.die_um2==169.1 and gt.power_uw==369.7 and gt.drc==0
def test_report_json():
    r=json.loads((ROOT/"artifacts/gt2n/hello_soc/6_report.json").read_text())
    assert r["finish__timing__tns"]==0 if "finish__timing__tns" in r else r["finish__timing__setup__tns"]==0
    assert abs(r["finish__timing__fmax"]/1e9-3.066)<0.01
def test_parity_log_exists():
    assert (ROOT/"artifacts/local/hk1_parity.log").exists()
def test_doi_in_readme():
    assert "10.5281/zenodo.25451530" in (ROOT/"README.md").read_text()
