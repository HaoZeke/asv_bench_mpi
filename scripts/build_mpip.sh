#!/usr/bin/env bash
# Build LLNL mpiP against the active MPI (mpicc on PATH).
set -euo pipefail
PREFIX="${ASV_MPIP_PREFIX:-$HOME/local/mpip}"
SRC="${ASV_MPIP_SRC:-$HOME/tmp/mpiP-src}"
MPIP_REF="${ASV_MPIP_REF:-8a2ae9e9458af16f6271b3280b1d5dbe4f121388}"

mkdir -p "$(dirname "$SRC")" "$PREFIX"
if [[ ! -d "$SRC/.git" ]]; then
  rm -rf "$SRC"
  git init -q "$SRC"
  git -C "$SRC" remote add origin https://github.com/LLNL/mpiP.git
  git -C "$SRC" fetch -q --depth 1 origin "$MPIP_REF"
  git -C "$SRC" checkout -q FETCH_HEAD
fi
cd "$SRC"

# Generate configure if needed (autotools projects sometimes ship it)
if [[ ! -x ./configure ]]; then
  if [[ -f ./configure.ac ]]; then
    autoreconf -if || true
  fi
fi

export CC="${CC:-mpicc}"
export CXX="${CXX:-mpicxx}"

# Match mpiP's MPI_Pready_list wrapper signature to the active <mpi.h>.
# OpenMPI 5.0.x declares `int partition_list[]` without `const`, which
# conflicts with mpiP's `mpip_const_int_t` (`const int`) under MPI >= 3.
if [[ -f mpi.partitioned.protos.txt ]] && grep -q 'MPI_Pready_list.*mpip_const_int_t' mpi.partitioned.protos.txt; then
  probe_c="$(mktemp "${TMPDIR:-/tmp}/mpip-pready-XXXXXX.c")"
  probe_o="${probe_c%.c}.o"
  cat >"$probe_c" <<'EOF'
#include <mpi.h>
int MPI_Pready_list(int length, int partition_list[], MPI_Request request);
EOF
  nonconst_ok=0
  if "$CC" -c "$probe_c" -o "$probe_o" >/dev/null 2>&1; then
    nonconst_ok=1
  fi
  cat >"$probe_c" <<'EOF'
#include <mpi.h>
int MPI_Pready_list(int length, const int partition_list[], MPI_Request request);
EOF
  const_ok=0
  if "$CC" -c "$probe_c" -o "$probe_o" >/dev/null 2>&1; then
    const_ok=1
  fi
  rm -f "$probe_c" "$probe_o"
  if [[ "$nonconst_ok" -eq 1 && "$const_ok" -eq 0 ]]; then
    python3 -c '
from pathlib import Path
p = Path("mpi.partitioned.protos.txt")
s = p.read_text(encoding="utf-8")
old = "int MPI_Pready_list ( int length, mpip_const_int_t partition_list[], MPI_Request request )"
new = "int MPI_Pready_list ( int length, int partition_list[], MPI_Request request )"
assert old in s, "expected MPI_Pready_list prototype in mpi.partitioned.protos.txt"
p.write_text(s.replace(old, new, 1), encoding="utf-8")
'
    rm -f mpiP-wrappers.c mpiP-wrappers.o
  fi
fi

# Prefer shared library
CFG=(--prefix="$PREFIX")
# binutils for BFD if present
if [[ -d /usr/include ]]; then
  CFG+=(--with-binutils-dir=/usr)
fi

if [[ ! -f Makefile ]]; then
  ./configure "${CFG[@]}" CC="$CC" CXX="$CXX" || ./configure --prefix="$PREFIX" CC="$CC"
fi
make -j"${SLURM_CPUS_PER_TASK:-$(nproc 2>/dev/null || echo 2)}"
make install || true

LIB=""
for cand in \
  "$PREFIX/lib/libmpiP.so" \
  "$PREFIX/lib64/libmpiP.so" \
  "$SRC/libmpiP.so" \
  "$SRC/.libs/libmpiP.so"
do
  if [[ -f "$cand" ]]; then LIB="$cand"; break; fi
done
if [[ -z "$LIB" ]]; then
  LIB="$(find "$SRC" "$PREFIX" -name 'libmpiP.so' 2>/dev/null | head -1 || true)"
fi
if [[ -z "$LIB" || ! -f "$LIB" ]]; then
  echo "libmpiP.so not found after build; tree:" >&2
  find "$SRC" -name '*mpiP*' 2>/dev/null | head -40 >&2
  exit 1
fi
mkdir -p "$PREFIX/lib"
if [[ "$LIB" != "$PREFIX/lib/libmpiP.so" ]]; then
  cp -a "$LIB" "$PREFIX/lib/libmpiP.so" 2>/dev/null || cp -a "$LIB" "$PREFIX/lib/"
  LIB="$PREFIX/lib/libmpiP.so"
fi
echo "Installed libmpiP to $LIB"
echo "export ASV_MPIP_LIB=$LIB"
