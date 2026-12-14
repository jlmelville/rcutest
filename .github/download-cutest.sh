#!/bin/sh
# Fetch the x86-64 Linux test installation into a new directory.
set -eu
mkdir "${1:?Supply a new directory for CUTEst}"
cd "$1"
mkdir sif

download() {
    curl --fail --silent --show-error --location --retry 2 --max-time 90 "$1" -o "$2"
    printf '%s  %s\n' "$3" "$2" | sha256sum -c -
}

releases=https://github.com/ralna
download "$releases/CUTEst/releases/download/v2.7.2/CUTEst_binaries.v2.7.2.x86_64-linux-gnu-libgfortran5.tar.gz" \
    CUTEst.tar.gz 6b85ede996209aae127d7a21017f6aad3a38c44663ea37c764a209a3ea52b0d1
download "$releases/SIFDecode/releases/download/v3.1.2/SIFDecode_binaries.v3.1.2.x86_64-linux-gnu-libgfortran5.tar.gz" \
    SIFDecode.tar.gz 78e85da8eeb5dc4714236ee80b32bd11727d765f0d17c9014598662fe8421fb1
tar -xzf CUTEst.tar.gz
tar -xzf SIFDecode.tar.gz

sif=https://raw.githubusercontent.com/ralna/SIF/6176c34abefa4444c6f4e65c5bfd5d88e4a20d75
download "$sif/ARWHEAD.SIF" sif/ARWHEAD.SIF 9f9985c549ccf1788785232148ecf3105e292f8b493a69d92b35c4acbd0edf8b
download "$sif/SROSENBR.SIF" sif/SROSENBR.SIF 796cc0a84066e00923b0adbb9357602f717b334d10707b7dcfec5352cbc98d7e
download "$sif/GENHUMPS.SIF" sif/GENHUMPS.SIF 60dbabf078366c61966d5175940e82d6537768a85750220b2f0cdf3a00103904
