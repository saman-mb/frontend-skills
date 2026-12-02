.PHONY: test live lint

lint:
	./tests/plugins_test.sh

test: lint
	cd skills/ios-sim-driver/driver && swift test
	./tests/install_test.sh

live:
	./tests/live.sh
