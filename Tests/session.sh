#!/bin/bash
# Generate a temporary, unprivileged build of the full session path.
set -euo pipefail
tmp=$(mktemp -d /private/tmp/owl-test-XXXXXXXXXX)
trap 'rm -rf "$tmp"' EXIT
cat >"$tmp/pmset" <<EOF2
#!/bin/sh
echo "\$3" > "$tmp/state"
EOF2
cat >"$tmp/ioreg" <<'EOF2'
#!/bin/sh
echo '"SleepDisabled" = No'
EOF2
chmod +x "$tmp/ioreg" "$tmp/pmset"
sed -e "s|/usr/bin/pmset|$tmp/pmset|g" -e "s|/usr/sbin/ioreg|$tmp/ioreg|g" Sources/guard.pl >"$tmp/guard.pl"
{
  echo 'static const char guardSource[] = {'
  od -An -v -tu1 "$tmp/guard.pl" | awk '{for(i=1;i<=NF;i++) printf "%s,",$i; print ""}'
  echo '0};'
} >"$tmp/Guard.inc"
# OWL_TEST_APPROVAL simulates a declined prompt or a guard that never starts.
sed -e 's/ with administrator privileges with prompt (item 2 of argv)//' \
    -e 's/"set cmd to item 1 of argv\\n"/"set cmd to item 1 of argv\\nset mode to system attribute \\"OWL_TEST_APPROVAL\\"\\nif mode is \\"decline\\" then error number -128\\nif mode is \\"lost\\" then return\\n"/' \
    -e "s/uid!=0/uid!=getuid()/" \
    -e "s|/usr/bin/pmset|$tmp/pmset|g" \
    -e '/^NSInteger SleepDisabled(void) {/,/^}/c\
NSInteger SleepDisabled(void) { return [[NSString stringWithContentsOfFile:@"'"$tmp"'/state" encoding:NSUTF8StringEncoding error:NULL] integerValue]; }' \
    -e '/_task.standardError=/d' Sources/Power.m >"$tmp/Power.m"
grep -q OWL_TEST_APPROVAL "$tmp/Power.m"
if grep -qE '/usr/bin/pmset|administrator privileges' "$tmp/Power.m" "$tmp/guard.pl"; then exit 1; fi
"$@" "$tmp/Power.m" Sources/Art.m Tests/Session.m -o "$tmp/session"
"$tmp/session"
test "$(cat "$tmp/state")" = 0
