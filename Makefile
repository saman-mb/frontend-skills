.PHONY: test live lint

lint:
	python3 -c 'import json; json.load(open(".claude-plugin/marketplace.json")); json.load(open(".claude-plugin/plugin.json"))'
	python3 -c 'import pathlib,re; t=pathlib.Path("skills/ios-sim-driver/SKILL.md").read_text(); m=re.match(r"---\n(.*?)\n---", t, re.S); assert m and "name:" in m.group(1) and "description:" in m.group(1)'

test: lint
	cd skills/ios-sim-driver/driver && swift test
	./tests/install_test.sh

live:
	./tests/live.sh
