#!/bin/sh
set -eu

# Differential BloodyOS `bloody-coreutils` vs GNU coreutils/tar/gzip/grep/sed/find/diff.
# Written strictly in POSIX sh (zero bashisms) so it runs identically under dash,
# busybox ash, and bash.
#
# Usage: [BLOODY_COREUTILS=/path/to/bloody-coreutils] ./tests/coreutils/run.sh

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
ROOT="$(CDPATH= cd -- "$SCRIPT_DIR/../.." && pwd)"
cd "$ROOT"

LC_ALL=C
export LC_ALL

if [ -d "$HOME/.blood/bin" ]; then
  PATH="$HOME/.blood/bin:$PATH"
  export PATH
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/bnix-cu-diff-XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

CU="${BLOODY_COREUTILS:-$WORK/bloody-coreutils}"
if [ ! -x "$CU" ]; then
  blood build bloody_coreutils.main --release -o "$CU" >/dev/null
fi

checks=0
fail() {
  printf 'COREUTILS DIFF FAIL: %s\n' "$*" >&2
  exit 1
}
ok() {
  checks=$((checks + 1))
}

# Compare stdout and exit code of bloody-coreutils <cmd> vs GNU <cmd>.
diff_cmd() {
  label="$1"
  cmd="$2"
  shift 2
  gnu_bin="$(command -v "$cmd" 2>/dev/null || true)"
  if [ -z "$gnu_bin" ]; then
    return 0
  fi
  ours_rc=0
  theirs_rc=0
  "$CU" "$cmd" "$@" >"$WORK/ours.out" 2>"$WORK/ours.err" || ours_rc=$?
  "$gnu_bin" "$@" >"$WORK/gnu.out" 2>"$WORK/gnu.err" || theirs_rc=$?
  if [ "$ours_rc" -ne "$theirs_rc" ]; then
    fail "$label exit code: ours=$ours_rc gnu=$theirs_rc (stderr=$(cat "$WORK/ours.err"))"
  fi
  if ! cmp -s "$WORK/ours.out" "$WORK/gnu.out"; then
    printf -- '--- gnu (%s)\n' "$label" >&2
    cat "$WORK/gnu.out" >&2
    printf -- '+++ ours (%s)\n' "$label" >&2
    cat "$WORK/ours.out" >&2
    fail "$label stdout mismatch"
  fi
  ok
}

diff_stdin() {
  label="$1"
  infile="$2"
  cmd="$3"
  shift 3
  gnu_bin="$(command -v "$cmd" 2>/dev/null || true)"
  if [ -z "$gnu_bin" ]; then
    return 0
  fi
  ours_rc=0
  theirs_rc=0
  "$CU" "$cmd" "$@" <"$infile" >"$WORK/ours.out" 2>"$WORK/ours.err" || ours_rc=$?
  "$gnu_bin" "$@" <"$infile" >"$WORK/gnu.out" 2>"$WORK/gnu.err" || theirs_rc=$?
  if [ "$ours_rc" -ne "$theirs_rc" ]; then
    fail "$label exit code: ours=$ours_rc gnu=$theirs_rc (stderr=$(cat "$WORK/ours.err"))"
  fi
  if ! cmp -s "$WORK/ours.out" "$WORK/gnu.out"; then
    printf -- '--- gnu (%s)\n' "$label" >&2
    cat "$WORK/gnu.out" >&2
    printf -- '+++ ours (%s)\n' "$label" >&2
    cat "$WORK/ours.out" >&2
    fail "$label stdout mismatch"
  fi
  ok
}

# Prepare fixtures
mkdir -p "$WORK/data/sub" "$WORK/empty"
printf 'alpha 1\nbeta 22\nGAMMA 333\nalpha 1\ndelta 4\n' > "$WORK/data/words.txt"
printf 'a:1:x\nb:2:y\nc:3:z\n' > "$WORK/data/colon.txt"
printf 'no-newline' > "$WORK/data/nonl.txt"
: > "$WORK/data/empty.txt"
printf '\000\001\002binary\377\n' > "$WORK/data/bin.dat"
printf 'hello world\n' > "$WORK/data/a.txt"
printf 'hello blood\n' > "$WORK/data/b.txt"
printf 'nested\n' > "$WORK/data/sub/nest.txt"
ln -s a.txt "$WORK/data/link.txt"

# 1. Text / pipe utilities
diff_cmd "echo plain" echo hello world
diff_cmd "echo -n" echo -n no-newline
diff_cmd "true" true
diff_cmd "false" false
diff_cmd "basename basic" basename /usr/local/bin/blood
diff_cmd "basename trailing slash" basename /usr/local/bin/
diff_cmd "dirname basic" dirname /usr/local/bin/blood
diff_cmd "dirname trailing slash" dirname /usr/local/bin/
diff_cmd "cat file" cat "$WORK/data/words.txt"
diff_cmd "cat empty" cat "$WORK/data/empty.txt"
diff_stdin "cat stdin" "$WORK/data/bin.dat" cat
diff_cmd "head default" head "$WORK/data/words.txt"
diff_cmd "head -n 2" head -n 2 "$WORK/data/words.txt"
diff_cmd "head -n2 attached" head -n2 "$WORK/data/words.txt"
diff_cmd "head -2 legacy" head -2 "$WORK/data/words.txt"
diff_cmd "head empty" head -n 3 "$WORK/data/empty.txt"
diff_cmd "tail -n 2" tail -n 2 "$WORK/data/words.txt"
diff_cmd "tail -n2 attached" tail -n2 "$WORK/data/words.txt"
diff_cmd "tail empty" tail -n 3 "$WORK/data/empty.txt"
diff_cmd "wc -l" wc -l "$WORK/data/words.txt"
diff_cmd "wc -c" wc -c "$WORK/data/words.txt"
diff_stdin "wc -l empty" "$WORK/data/empty.txt" wc -l
diff_stdin "wc -c binary" "$WORK/data/bin.dat" wc -c
diff_cmd "sort plain" sort "$WORK/data/words.txt"
diff_cmd "sort -r" sort -r "$WORK/data/words.txt"
diff_cmd "sort -u" sort -u "$WORK/data/words.txt"
diff_cmd "sort -ru" sort -ru "$WORK/data/words.txt"
diff_cmd "sort empty" sort "$WORK/data/empty.txt"
diff_stdin "uniq plain" "$WORK/data/words.txt" uniq
diff_cmd "cut -d : -f 2" cut -d : -f 2 "$WORK/data/colon.txt"
diff_cmd "cut -d: -f3 attached" cut -d: -f3 "$WORK/data/colon.txt"
diff_stdin "tr translate" "$WORK/data/a.txt" tr a-z A-Z
diff_stdin "tr -d" "$WORK/data/a.txt" tr -d 'aeiou '
diff_stdin "tr empty" "$WORK/data/empty.txt" tr a-z A-Z
diff_cmd "seq 1 arg" seq 5
diff_cmd "seq 2 args" seq 2 6
diff_cmd "seq 3 args step" seq 1 2 9
diff_cmd "seq negative step" seq 5 -1 1

# 2. grep (BRE, ERE, fixed, flags, invalid regex exit 2)
diff_cmd "grep literal" grep alpha "$WORK/data/words.txt"
diff_cmd "grep BRE anchor" grep '^beta ' "$WORK/data/words.txt"
diff_cmd "grep BRE escaped" grep '^[a-z]\+ [0-9]\+$' "$WORK/data/words.txt"
diff_cmd "grep -E alt" grep -E '^(alpha|delta)' "$WORK/data/words.txt"
diff_cmd "grep -Ei" grep -Ei 'ALPHA|gamma' "$WORK/data/words.txt"
diff_cmd "grep -Eivn" grep -Eivn 'alpha|gamma' "$WORK/data/words.txt"
diff_cmd "grep -F metachar" grep -F '^alpha' "$WORK/data/words.txt"
diff_cmd "grep -q hit" grep -q 'beta' "$WORK/data/words.txt"
diff_cmd "grep -q miss" grep -q 'nope' "$WORK/data/words.txt"
diff_cmd "grep miss" grep 'zzzzz' "$WORK/data/words.txt"
diff_cmd "grep invalid regex" grep -E '[unclosed' "$WORK/data/words.txt"
diff_stdin "grep empty stdin" "$WORK/data/empty.txt" grep -v 'anything'

# 3. sed (BRE, ERE, -n, p, d, global, backrefs)
diff_cmd "sed s basic" sed 's/world/blood/' "$WORK/data/a.txt"
diff_cmd "sed s global" sed 's/l/L/g' "$WORK/data/a.txt"
diff_cmd "sed delete line 2" sed '2d' "$WORK/data/words.txt"
diff_cmd "sed -n /pattern/p" sed -n '/GAMMA/p' "$WORK/data/words.txt"
diff_cmd "sed -E backrefs" sed -E 's/([a-z]+):([0-9]+):([a-z]+)/\3=\2:\1/' "$WORK/data/colon.txt"
diff_cmd "sed -E ampersand" sed -E 's/[0-9]+/[&]/g' "$WORK/data/words.txt"
diff_stdin "sed empty stdin" "$WORK/data/empty.txt" sed 's/a/b/'
cp "$WORK/data/a.txt" "$WORK/data/in_place.txt"
"$CU" sed -i 's/world/bloodyos/' "$WORK/data/in_place.txt"
[ "$(cat "$WORK/data/in_place.txt")" = "hello bloodyos" ] || fail "sed -i mismatch"
ok

# 4. diff (exit codes + unified/brief/ignore-space)
diff_cmd "diff equal" diff -u "$WORK/data/a.txt" "$WORK/data/a.txt"
diff_cmd "diff -q equal" diff -q "$WORK/data/a.txt" "$WORK/data/a.txt"
diff_cmd "diff -q differ" diff -q "$WORK/data/a.txt" "$WORK/data/b.txt"
ours_drc=0
"$CU" diff -u "$WORK/data/a.txt" "$WORK/data/b.txt" >"$WORK/diff.out" || ours_drc=$?
[ "$ours_drc" -eq 1 ] || fail "diff -u exit code expected 1 got $ours_drc"
grep -q '^-hello world$' "$WORK/diff.out" || fail "diff -u missing deletion line"
grep -q '^+hello blood$' "$WORK/diff.out" || fail "diff -u missing addition line"
ok
ours_wrc=0
printf 'a  b\n' > "$WORK/data/ws1.txt"
printf 'ab\n' > "$WORK/data/ws2.txt"
"$CU" diff -w "$WORK/data/ws1.txt" "$WORK/data/ws2.txt" >/dev/null || ours_wrc=$?
[ "$ours_wrc" -eq 0 ] || fail "diff -w expected 0 got $ours_wrc"
ok

# 5. find (sorted comparison vs GNU find)
if command -v find >/dev/null 2>&1; then
  "$CU" find "$WORK/data" -type f -name '*.txt' | LC_ALL=C sort > "$WORK/ours.find"
  find "$WORK/data" -type f -name '*.txt' | LC_ALL=C sort > "$WORK/gnu.find"
  cmp -s "$WORK/ours.find" "$WORK/gnu.find" || fail "find -type f -name mismatch"
  ok
  "$CU" find "$WORK/data" -maxdepth 1 -type d | LC_ALL=C sort > "$WORK/ours.find2"
  find "$WORK/data" -maxdepth 1 -type d | LC_ALL=C sort > "$WORK/gnu.find2"
  cmp -s "$WORK/ours.find2" "$WORK/gnu.find2" || fail "find -maxdepth 1 -type d mismatch"
  ok
fi

# 6. FS, hash, env, and archive round-trips
diff_cmd "sha256sum file" sha256sum "$WORK/data/words.txt"
diff_cmd "sha256sum binary" sha256sum "$WORK/data/bin.dat"
diff_cmd "sha256sum empty" sha256sum "$WORK/data/empty.txt"
diff_cmd "readlink" readlink "$WORK/data/link.txt"
diff_cmd "ls plain" ls "$WORK/data"
diff_cmd "ls -a" ls -a "$WORK/empty"
diff_cmd "stat -c %s" stat -c %s "$WORK/data/a.txt"
diff_cmd "stat -c %a" stat -c %a "$WORK/data/a.txt"
diff_cmd "env -i" env -i FOO=bar /bin/sh -c 'printf "%s\n" "$FOO"'
diff_cmd "uname -s" uname -s
diff_cmd "uname -m" uname -m
diff_cmd "hostname" hostname
diff_cmd "printenv HOME" printenv HOME

# tee -a
printf 'one\n' > "$WORK/tee_in.txt"
"$CU" tee "$WORK/tee_out.txt" < "$WORK/tee_in.txt" > "$WORK/tee_stdout.txt"
"$CU" tee -a "$WORK/tee_out.txt" < "$WORK/tee_in.txt" > /dev/null
[ "$(cat "$WORK/tee_stdout.txt")" = "one" ] || fail "tee stdout mismatch"
[ "$(wc -l < "$WORK/tee_out.txt" | tr -d ' ')" = "2" ] || fail "tee -a count mismatch"
ok

# tar + gzip + gunzip + zcat round-trip (binary + nested dir + symlink)
mkdir -p "$WORK/tar_dst" "$WORK/tar_gnu"
"$CU" tar -czf "$WORK/archive.tar.gz" -C "$WORK/data" .
"$CU" tar -xzf "$WORK/archive.tar.gz" -C "$WORK/tar_dst"
if command -v tar >/dev/null 2>&1; then
  tar -xzf "$WORK/archive.tar.gz" -C "$WORK/tar_gnu"
  cmp -s "$WORK/data/bin.dat" "$WORK/tar_gnu/bin.dat" || fail "GNU tar could not extract bloody tar binary"
  cmp -s "$WORK/data/sub/nest.txt" "$WORK/tar_gnu/sub/nest.txt" || fail "GNU tar nested mismatch"
  ok
fi
cmp -s "$WORK/data/bin.dat" "$WORK/tar_dst/bin.dat" || fail "tar binary round-trip mismatch"
ok
"$CU" gzip -c "$WORK/data/bin.dat" > "$WORK/bin.dat.gz"
"$CU" gunzip -c "$WORK/bin.dat.gz" > "$WORK/bin.out"
cmp -s "$WORK/data/bin.dat" "$WORK/bin.out" || fail "gzip/gunzip binary round-trip mismatch"
"$CU" zcat "$WORK/bin.dat.gz" > "$WORK/bin.zcat"
cmp -s "$WORK/data/bin.dat" "$WORK/bin.zcat" || fail "zcat binary round-trip mismatch"
ok
# Corrupt gzip stream must exit non-zero
printf 'not-a-gzip-stream' > "$WORK/bad.gz"
if "$CU" gunzip -c "$WORK/bad.gz" >/dev/null 2>&1; then
  fail "gunzip accepted corrupt stream"
fi
ok

# cp -r, mv, ln -sf, rm -rf, mkdir -p, touch
"$CU" mkdir -p "$WORK/fs/a/b"
"$CU" touch "$WORK/fs/a/b/f"
"$CU" cp -r "$WORK/fs/a" "$WORK/fs/a2"
"$CU" mv "$WORK/fs/a2/b/f" "$WORK/fs/a2/b/g"
"$CU" ln -sf g "$WORK/fs/a2/b/lnk"
[ "$("$CU" readlink "$WORK/fs/a2/b/lnk")" = "g" ] || fail "ln -sf/readlink mismatch"
"$CU" rm -rf "$WORK/fs"
[ ! -e "$WORK/fs" ] || fail "rm -rf left directory"
ok

# Newer M3/post-M3 applets & flags (xz, zstd, cmp, xargs, rmdir, realpath, yes, chmod, wc -w, sort -n, uniq -d/-u, diff, find, sed)
printf '10\n2\n30\n1\n' > "$WORK/nums.txt"
printf 'a\na\nb\nc\nc\nd\n' > "$WORK/dups.txt"
diff_cmd "wc -w file" wc -w "$WORK/data/words.txt"
diff_cmd "sort -n" sort -n "$WORK/nums.txt"
diff_cmd "uniq -d" uniq -d "$WORK/dups.txt"
diff_cmd "uniq -u" uniq -u "$WORK/dups.txt"
diff_cmd "diff -u same" diff -u "$WORK/data/a.txt" "$WORK/data/a.txt"
diff_cmd "diff -q diff" diff -q "$WORK/data/a.txt" "$WORK/data/b.txt"
diff_cmd "cmp -s same" cmp -s "$WORK/data/bin.dat" "$WORK/data/bin.dat"
diff_cmd "cmp -s diff" cmp -s "$WORK/data/a.txt" "$WORK/data/b.txt"
diff_cmd "cmp -l" cmp -l "$WORK/data/a.txt" "$WORK/data/b.txt"
diff_cmd "cmp -n 2" cmp -n 2 "$WORK/data/a.txt" "$WORK/data/b.txt"
diff_cmd "realpath link" realpath "$WORK/data/link.txt"
diff_cmd "sed subst" sed 's/alpha/OMEGA/g' "$WORK/data/words.txt"
diff_cmd "sed -n p" sed -n '/beta/p' "$WORK/data/words.txt"
# find output order in GNU follows raw readdir; compare sorted sets
g_find="$(find "$WORK/data" -type f -name '*.txt' | LC_ALL=C sort)"
o_find="$("$CU" find "$WORK/data" -type f -name '*.txt' | LC_ALL=C sort)"
[ "$g_find" = "$o_find" ] || fail "find -type f -name mismatch"
ok

# xz / unxz / xzcat round-trip + corrupt rejection
"$CU" xz -c "$WORK/data/bin.dat" > "$WORK/bin.dat.xz"
"$CU" unxz -c "$WORK/bin.dat.xz" > "$WORK/bin.unxz"
cmp -s "$WORK/data/bin.dat" "$WORK/bin.unxz" || fail "xz/unxz binary round-trip mismatch"
"$CU" xzcat "$WORK/bin.dat.xz" > "$WORK/bin.xzcat"
cmp -s "$WORK/data/bin.dat" "$WORK/bin.xzcat" || fail "xzcat binary round-trip mismatch"
if "$CU" unxz -c "$WORK/bad.gz" >/dev/null 2>&1; then fail "unxz accepted corrupt stream"; fi
ok

# zstd / unzstd / zstdcat round-trip + corrupt rejection
"$CU" zstd -c "$WORK/data/bin.dat" > "$WORK/bin.dat.zst"
"$CU" unzstd -c "$WORK/bin.dat.zst" > "$WORK/bin.unzst"
cmp -s "$WORK/data/bin.dat" "$WORK/bin.unzst" || fail "zstd/unzstd binary round-trip mismatch"
"$CU" zstdcat "$WORK/bin.dat.zst" > "$WORK/bin.zstdcat"
cmp -s "$WORK/data/bin.dat" "$WORK/bin.zstdcat" || fail "zstdcat binary round-trip mismatch"
if "$CU" unzstd -c "$WORK/bad.gz" >/dev/null 2>&1; then fail "unzstd accepted corrupt stream"; fi
ok

# chmod symbolic + -R, rmdir -p, xargs -n 1 / -0 / -r
"$CU" mkdir -p "$WORK/pm/sub"
"$CU" touch "$WORK/pm/sub/f"
"$CU" chmod 664 "$WORK/pm/sub/f"
"$CU" chmod u+x,go-w "$WORK/pm/sub/f"
[ "$("$CU" stat -c %a "$WORK/pm/sub/f")" = "744" ] || fail "chmod symbolic mode unexpected: $("$CU" stat -c %a "$WORK/pm/sub/f")"
"$CU" chmod -R a+r "$WORK/pm"
ok
(cd "$WORK" && "$CU" rmdir -p pm/sub/missing 2>/dev/null || true)
"$CU" rm -f "$WORK/pm/sub/f"
(cd "$WORK" && "$CU" rmdir -p pm/sub)
[ ! -e "$WORK/pm" ] || fail "rmdir -p left directory"
ok
xout="$(printf 'one two three\n' | "$CU" xargs -n 1 "$CU" echo)"
[ "$xout" = "$(printf 'one\ntwo\nthree')" ] || fail "xargs -n 1 mismatch: $xout"
[ "$(printf '' | "$CU" xargs -r "$CU" echo should-not-run)" = "" ] || fail "xargs -r ran on empty input"
x0="$(printf 'a b\0c\0' | "$CU" xargs -0 -n 1 "$CU" echo)"
[ "$x0" = "$(printf 'a b\nc')" ] || fail "xargs -0 mismatch: $x0"
ok

# yes piped through streaming bloody-coreutils head (verifies SIGPIPE/EPIPE + bounded read)
[ "$(timeout 5 "$CU" yes hi | "$CU" head -n 3)" = "$(printf 'hi\nhi\nhi')" ] || fail "yes | head mismatch"
ok

# patch (single-file unified diff via pkg/diff): -i, -o, -p1, stdin, corrupt reject
printf 'alpha\nbeta\ngamma\n' > "$WORK/p_orig.txt"
printf 'alpha\nBETA\ngamma\n' > "$WORK/p_new.txt"
diff -u --label a/p_orig.txt --label b/p_orig.txt "$WORK/p_orig.txt" "$WORK/p_new.txt" > "$WORK/p.diff" || true
"$CU" patch -s -i "$WORK/p.diff" -o "$WORK/p_out.txt" "$WORK/p_orig.txt"
cmp -s "$WORK/p_new.txt" "$WORK/p_out.txt" || fail "patch -i -o mismatch"
cp "$WORK/p_orig.txt" "$WORK/p_in.txt"
"$CU" patch -s "$WORK/p_in.txt" < "$WORK/p.diff"
cmp -s "$WORK/p_new.txt" "$WORK/p_in.txt" || fail "patch stdin mismatch"
(cd "$WORK" && "$CU" patch -s -p1 -i p.diff)
cmp -s "$WORK/p_new.txt" "$WORK/p_orig.txt" || fail "patch -p1 header target mismatch"
if "$CU" patch -s -i "$WORK/bad.gz" "$WORK/p_orig.txt" >/dev/null 2>&1; then fail "patch accepted non-diff"; fi
ok

# free / ps / jq (pure Blood, zero C FFI)
"$CU" free -k | grep -q '^Mem:' || fail "free -k missing Mem: row"
"$CU" free -h | grep -q '^Swap:' || fail "free -h missing Swap: row"
ok
"$CU" ps -e | grep -q 'PID STAT CMD' || fail "ps -e missing header"
"$CU" ps -ef | grep -q 'PPID' || fail "ps -ef missing PPID header"
ok
[ "$(printf '{"a":{"b":[10,20]},"s":"hi","f":false}' | "$CU" jq -r '.s')" = "hi" ] || fail "jq -r .s mismatch"
[ "$(printf '{"a":{"b":[10,20]}}' | "$CU" jq '.a.b[-1]')" = "20" ] || fail "jq .a.b[-1] mismatch"
[ "$(printf '{"b":1,"a":2}' | "$CU" jq 'keys')" = '["a","b"]' ] || fail "jq keys mismatch"
if printf '{"f":false}' | "$CU" jq -e '.f' >/dev/null 2>&1; then fail "jq -e accepted false"; fi
ok

# awk (pure Blood, zero C FFI)
[ "$(printf 'a:10\nb:20\na:30\n' | "$CU" awk -F: '/^a/ { print $2 }')" = "$(printf '10\n30')" ] || fail "awk -F: /re/ mismatch"
[ "$(printf 'a:10\nb:20\na:30\n' | "$CU" awk -F: 'BEGIN { s = 0 } { s += $2 } END { print s }')" = "60" ] || fail "awk BEGIN/END sum mismatch"
[ "$(printf 'hello world\nfoo bar\n' | "$CU" awk 'NR == 2 { print $1, $2 }')" = "foo bar" ] || fail "awk NR==2 mismatch"
[ "$(printf '10:4\n' | "$CU" awk -F: '{ print $1 / $2, $1/$2, $2*2 }')" = "2.5 2.5 8" ] || fail "awk division/compact arithmetic mismatch"
[ "$("$CU" awk 'BEGIN { print 10 - 3 - 2, 8 / 4 / 2, 2+3*4 }')" = "5 1 14" ] || fail "awk left-assoc/precedence mismatch"
[ "$(printf 'foo\nbar\nbaz\n' | "$CU" awk '$1 ~ /^b/ { print $1 }')" = "$(printf 'bar\nbaz')" ] || fail "awk ~ mismatch"
[ "$(printf 'foo\nbar\nbaz\n' | "$CU" awk '$1 !~ /^b/ { print $1 }')" = "foo" ] || fail "awk !~ mismatch"
[ "$(printf '1\n2\n3\n' | "$CU" awk 'NR == 2 { next } { print $1 }')" = "$(printf '1\n3')" ] || fail "awk next mismatch"
printf 'NR == 2 { exit 7 }\n{ print $1 }\n' > "$WORK/prog.awk"
exit_rc=0
exit_out="$(printf 'a\nb\nc\n' | "$CU" awk -f "$WORK/prog.awk")" || exit_rc=$?
[ "$exit_rc" -eq 7 ] || fail "awk exit code mismatch: got $exit_rc"
[ "$exit_out" = "a" ] || fail "awk -f/exit output mismatch: got $exit_out"
ok

# bzip2 / bunzip2 / bzcat (pure Blood, zero C FFI, interop vs GNU/libbzip2)
printf 'hello bzip2 world! hello bzip2 world! hello bzip2 world!\n' > "$WORK/bz.in"
"$CU" bzip2 -c "$WORK/bz.in" > "$WORK/bz.blood.bz2"
[ "$("$CU" bzcat "$WORK/bz.blood.bz2")" = "$(cat "$WORK/bz.in")" ] || fail "bzcat round-trip mismatch"
if command -v bunzip2 >/dev/null 2>&1; then
  bunzip2 -c "$WORK/bz.blood.bz2" > "$WORK/bz.gnu.out"
  cmp -s "$WORK/bz.in" "$WORK/bz.gnu.out" || fail "system bunzip2 failed on bloody bzip2 output"
fi
if command -v bzip2 >/dev/null 2>&1; then
  bzip2 -c "$WORK/bz.in" > "$WORK/bz.gnu.bz2"
  "$CU" bunzip2 -c "$WORK/bz.gnu.bz2" > "$WORK/bz.blood.out"
  cmp -s "$WORK/bz.in" "$WORK/bz.blood.out" || fail "bloody bunzip2 failed on system bzip2 output"
fi
: > "$WORK/bz.empty"
"$CU" bzip2 -c "$WORK/bz.empty" > "$WORK/bz.empty.bz2"
[ "$("$CU" bzcat "$WORK/bz.empty.bz2" | wc -c | tr -d ' ')" = "0" ] || fail "bzip2 empty round-trip mismatch"
# Multi-block (>100KB) interop test when system bzip2/bunzip2 exist
awk_gen() { i=0; while [ "$i" -lt 4000 ]; do printf 'line %04d: bloody-nix pure-blood bzip2 block test\n' "$i"; i=$((i + 1)); done; }
awk_gen > "$WORK/bz.big"
"$CU" bzip2 -1 -c "$WORK/bz.big" > "$WORK/bz.big.blood.bz2"
"$CU" bzcat "$WORK/bz.big.blood.bz2" > "$WORK/bz.big.rt"
cmp -s "$WORK/bz.big" "$WORK/bz.big.rt" || fail "bzip2 multi-block self round-trip mismatch"
if command -v bunzip2 >/dev/null 2>&1; then
  bunzip2 -c "$WORK/bz.big.blood.bz2" > "$WORK/bz.big.gnu"
  cmp -s "$WORK/bz.big" "$WORK/bz.big.gnu" || fail "system bunzip2 failed on bloody multi-block bzip2"
fi
ok

# less (pure Blood, zero C FFI, non-TTY stream mode)
[ "$(printf 'alpha\nbeta\ngamma\n' | "$CU" less -N)" = "$(printf '     1  alpha\n     2  beta\n     3  gamma')" ] || fail "less -N mismatch"
[ "$(printf 'abcdefghij\n' | COLUMNS=5 "$CU" less -S)" = "abcde" ] || fail "less -S mismatch"
[ "$(printf 'one\ntwo match\nthree\n' | "$CU" less -i +/MATCH)" = "$(printf 'two match\nthree')" ] || fail "less -i +/pat mismatch"
ok

printf 'ok: coreutils differential suite passed (%d checks)\n' "$checks"
