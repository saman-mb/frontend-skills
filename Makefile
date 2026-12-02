.PHONY: test live lint qa-self-test

qa-self-test:
	$(MAKE) -C skills/ios-qa-loop self-test

lint:
	./tests/plugins_test.sh

test: lint qa-self-test
	cd skills/ios-sim-driver/driver && swift test
	./tests/install_test.sh

live:
	./tests/live.sh
