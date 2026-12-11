#!/bin/bash
# Run in the Gentoo stage3 the image is built from. Prints what its GCC
# accepts for M1 to M4 and which CPU features each choice turns on, so the
# compiler options in make.conf rest on evidence. It only compiles empty files.
set -u
gcc --version | head -1
echo
try() {
	if echo 'int main(void){return 0;}' | gcc "$@" -x c - -o /dev/null 2>/tmp/err; then
		local f; f=$(gcc "$@" -dM -E -x c /dev/null | grep -oE '__ARM_FEATURE_(SVE2?|SME2?|SVE_BITS|SM4|SHA3|SHA512|BF16_VECTOR_ARITHMETIC|MATMUL_INT8|FP16_FML|DOTPROD|CRYPTO|AES|SHA2|ATOMICS|RCPC|FRINT|JCVT|COMPLEX)\b' | sed 's/__ARM_FEATURE_//' | sort -u | xargs)
		echo "accepted: $*"
		echo "    turns on: $f"
	else
		echo "refused:  $* ($(head -1 /tmp/err))"
	fi
}
try -mcpu=apple-m4
try -mcpu=apple-m3
try -mcpu=apple-m2
try -mcpu=apple-m1
try -march=armv9.2-a
try -march=armv8.7-a
try -march=armv8.6-a+crypto+sha3+fp16fml
try -march=armv8.6-a+crypto+sha3+fp16fml -mtune=apple-m4
try -march=armv8.6-a+crypto+sha3+fp16fml -mtune=apple-m3
try -march=armv8.6-a+crypto+sha3+fp16fml -mtune=apple-m2
try -march=armv8.5-a+crypto+sha3+fp16fml -mtune=apple-m1
echo
echo "gcc -mcpu=apple-m4 selects:"
gcc -mcpu=apple-m4 -Q --help=target 2>/dev/null | grep -E '^\s+-m(arch|cpu|tune)=' || echo "    (not supported)"
