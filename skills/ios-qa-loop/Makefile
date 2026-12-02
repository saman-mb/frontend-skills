# Headless release gate. QA_ROOT is the app's qa directory.
# BASE_REF is the git ref the eval set is locked to.

QA_ROOT ?= qa
BASE_REF ?= origin/main
REPORT ?= ios-qa-report.json

.PHONY: gate integrity self-test example

gate:
	python3 scripts/run_gate.py --root "$(QA_ROOT)" --base-ref "$(BASE_REF)" --report "$(REPORT)"

integrity:
	python3 scripts/check_eval_integrity.py --root "$(QA_ROOT)" --base-ref "$(BASE_REF)"

self-test:
	python3 scripts/self_test_integrity.py

example:
	python3 scripts/run_gate.py --example --report "$(REPORT)"
