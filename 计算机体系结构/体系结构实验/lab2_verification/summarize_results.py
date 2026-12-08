"""Audit successful runs and write a compact, reproducible result manifest."""
from pathlib import Path
import csv
import hashlib
import json
import re

root = Path(__file__).resolve().parent
results = root / 'results'
prediction = list(csv.DictReader((results/'lab2_prediction.csv').open()))
baseline = list(csv.DictReader((results/'lab2_baseline.csv').open()))
assert len(prediction) == len(baseline) == 9
assert 'ALL TESTS PASSED' in (results/'lab2_prediction.log').read_text()
assert 'ALL TESTS PASSED' in (results/'lab2_baseline.log').read_text()
assert 'GUI_PROJECT_SIMULATION_FINISHED' in (results/'gui_project_simulation.log').read_text()
assert 'CPU_SYNTHESIS_PASSED' in (results/'synthesis.log').read_text()
course = (results/'course_simulation.log').read_text()
assert course.count('\nAccepted\n') == 3
assert 'COURSE_SIMULATIONS_FINISHED' in course
# Save clearly labelled result excerpts from the completed batch transcript.
for match in re.finditer(r'Running test case ([012])\.\.\..*?\$finish called[^\n]*', course, re.S):
    (results/f'course_case{match[1]}.log').write_text(
        '# Result excerpt from course_simulation.log\n'+match[0]+'\n', encoding='utf-8')

cases = []
for p,b in zip(prediction[:4],baseline[:4]):
    assert int(p['cycles']) <= int(p['limit'])
    cases.append(dict(case=int(p['case']), cycles=int(p['cycles']),
                      baseline_cycles=int(b['cycles']), limit=int(p['limit']),
                      writes=int(p['writes']), stores=int(p['stores']),
                      branch_accuracy=round(int(p['correct'])/int(p['branches']),6),
                      conditional_accuracy=round(int(p['conditional_correct'])/int(p['conditional']),6)))
for a,b in zip(prediction[:4],reversed(prediction[5:])):
    assert a['case'] == b['case'] and a['cycles'] == b['cycles']
sources = {p.name:hashlib.sha256(p.read_bytes()).hexdigest()
           for p in sorted((root.parent/'cpu_lab2').glob('*')) if p.suffix in ('.v','.h')}
summary = dict(tool='Vivado/XSim 2019.2', cases=cases,
               independent_regression='9 runs passed', course_environment='0/1/2 Accepted',
               synthesis='passed', fpga_download='not performed', source_sha256=sources)
(results/'summary.json').write_text(json.dumps(summary,indent=2), encoding='utf-8')
print(json.dumps(summary,indent=2))
