# Engine errors in a Godot log (#280). Source it.
# A run can exit 0 and pass every assertion while the engine logs an error: #250's freed lambda
# capture got into a visual case that way. So the runners fail on any `ERROR:` line, the matcher
# test.sh and smoke's boot already use. It covers `SCRIPT ERROR:`, `USER ERROR:` (push_error) and
# the dummy renderer's `Parameter "m" is null` (#92) too.

# engine_errors LOG...: print each `ERROR:` line with the `at:` line under it (the first 10) and
# succeed if there was one.
engine_errors() {
  awk '/ERROR:/ { n++; show = n <= 10; if (show) print; next }
       show && /^[[:space:]]*at: / { print }
       { show = 0 }
       END { if (n > 10) print "... " n - 10 " more ERROR: lines"; exit n == 0 }' "$@"
}
