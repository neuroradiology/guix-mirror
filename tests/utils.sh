# Utility functions for shell tests.

# This checks that the connection to the test store can be established; it
# also ensures the %guile-bootstrap package needed to run derivations is
# available.
test_store_usable_p () {
    guile -c '(use-modules (guix tests)) \
(exit (if (open-connection-for-tests) 0 1))' 2> /dev/null
}

skip_unless_test_store_is_usable () {
    if ! test_store_usable_p; then
        echo "Skipping due to unusable test store"
        echo "Hint: Run tests in networked environment, at least once."
       exit 77;
    fi
}
