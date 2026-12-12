"""Exercise the actual Make shell recipe without a network or Rust build."""

import shutil
import subprocess
from pathlib import Path

import pytest


@pytest.mark.parametrize(
    "failure, expected, success",
    [
        ("", "acquire compute upload release", True),
        ("exists", "acquire", True),
        ("busy", "acquire", True),
        ("acquire", "acquire", False),
        ("compute", "acquire compute release", False),
        ("upload", "acquire compute upload release", False),
        ("release", "acquire compute upload release", False),
    ],
)
@pytest.mark.parametrize("paper", ["AATA", "BL/AATA"])
def test_lemma_lock(tmp_path, paper, failure, expected, success):
    stub = tmp_path / "worker"
    stub.write_text(
        """#!/bin/sh
set -eu
case "$1 $2" in
    "-m impresso_cookbook.manage_s3_wip") step=$3 ;;
    "lib/s3_lemmafreq.py compute") step=compute ;;
    "-m impresso_cookbook.local_to_s3") step=upload ;;
    *) exit 99 ;;
esac
echo "$step" >> "$BUILD_DIR/events"
if [ "$step" = acquire ]; then
    [ "$4" = --watch-pid ] && [ "$5" -gt 1 ] && kill -0 "$5" || exit 10
    case "$FAIL" in exists) exit 2 ;; busy) exit 3 ;; esac
    echo "$7" > "$BUILD_DIR/target"
    echo owner
else
    [ "$IMPRESSO_WIP_ID" = owner ]
    case "$step" in
        upload) [ "$8" = "$(cat "$BUILD_DIR/target")" ] ;;
        release) [ "$5" = "$(cat "$BUILD_DIR/target")" ] ;;
    esac
fi
if [ "$FAIL" = "$step" ]; then exit 1; fi
"""
    )
    stub.chmod(0o755)
    make = shutil.which("remake") or shutil.which("gmake") or "make"
    result = subprocess.run(
        [
            make, "CFG=/dev/null", f"BUILD_DIR={tmp_path}", f"PYTHON={stub}",
            "ALL_NEWSPAPERS=BL/AATA", "LEMMAFREQ_BIN=/bin/true",
            "-o", "/bin/true", f"FAIL={failure}", f"compute-lemma-frequencies-{paper}-en",
        ],
        cwd=Path(__file__).resolve().parents[1],
    )
    assert (tmp_path / "events").read_text().split() == expected.split()
    assert (result.returncode == 0) == success
