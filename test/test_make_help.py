"""Check project help against the pinned cookbook without S3 or local config."""

import re
import shutil
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MAKE = shutil.which("remake") or shutil.which("gmake") or "make"


def run_make(*args):
    return subprocess.run(
        [MAKE, "CFG=config.local.sample.mk", *args],
        cwd=ROOT, text=True, capture_output=True, check=True,
    ).stdout


def test_help_topics():
    index = run_make()
    assert index == run_make("help")
    topics = re.findall(r"^ +make (help-[a-z-]+) +#", index, re.M)
    assert {"help-setup", "help-aws", "help-processing", "help-sync"} <= set(topics)
    output = run_make(*topics)
    assert "uv sync --locked" in output
    assert "make update-requirements" in output
    assert "make sync-langident-final" in output
    assert "make setup-lemmafreq" in output
    assert "LINGPROC_LANGIDENT_NEEDED=0" in output
    assert "140-processed-data-sandbox/lingproc/" in output
    assert "pipenv" not in output.lower()
    assert "check-python-installation" not in output
    assert "PROCESSING_S3_OUTPUT_DRY_RUN=" not in output


def test_help_honors_overrides():
    output = run_make(
        "help-processing", "help-sync", "LINGPROC_LANGIDENT_NEEDED=1",
        "NEWSPAPER=BL/AATA", "LINGPROC_CHUNK_SIZE=1234",
    )
    assert "LINGPROC_LANGIDENT_NEEDED=1" in output
    assert "NEWSPAPER=BL/AATA" in output
    assert "LINGPROC_CHUNK_SIZE=1234" in output


def test_help_keeps_real_recipes_for_mixed_goals():
    output = run_make(
        "-n", "help-setup", "help-aws", "help-processing",
        "check-spacy-pipelines", "update-requirements", "mv-s3-folder-dryrun",
        "processing-target",
    )
    assert "-m spacy validate" in output
    assert "uv export" in output
    assert "aws s3 mv --recursive --dryrun" in output
    assert "No rebuilt input stamps found" in output
