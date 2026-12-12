# Information on impresso linguistic preprocessing

This repository implements the following linguistic processing steps:

- POS tagging
- NER tagging
- improved lemmatization

We do this for the following languages:

- fr
- de
- lb (only POS tagging)
- en

The Luxembourgish language model is taken from
https://github.com/PeterGilles/Luxembourgish-language-resources/tree/master/lux-tagger-July2023/model-best
und unknown licencing status. We set the version and name in the model's meta data to lux-tagger-July2023.

## Prerequisites

The build process has been tested on modern Linux and macOS systems and requires
Python 3.11. Under Ubuntu/Debian, make sure to have the following packages installed:

```sh
# install linux tools and python3.11 according on Debian/Ubuntu
sudo bash cookbook/install_apt.sh

# on macos with brew
sudo bash cookbook/install_brew.sh
```

On macOS, use GNU Make via `remake` or `gmake` when running Make targets. The
examples in this README are still written with the command name `make`, which is
the command name used in the Makefiles and documentation.

Install [uv](https://docs.astral.sh/uv/) (on macOS, `brew install uv`).
To create a new checkout, run the following. The recursive clone supplies the
editable Python package in `cookbook/lib` at the same revision as the Make rules.

```sh
git clone --recursive https://github.com/impresso/impresso-linguistic-processing-cookbook.git
cd impresso-linguistic-processing-cookbook
uv sync --locked
source .venv/bin/activate
```

For an existing checkout, run `git submodule update --init --recursive` after
pulling the parent revision, then `uv sync --locked`. Activate the environment
as above for the plain `python` and AWS CLI examples. Make detects `.venv`.
The lock includes the spaCy model wheels. The Luxembourgish model lives in
`models/lb_model/model-best`. Use `uv sync --locked --no-dev` to omit notebooks,
pytest and the AWS CLI if those tools are provided separately or unnecessary.

Edit `pyproject.toml` for dependency changes, then run `make update-requirements`
and `uv sync --locked`. Commit `uv.lock` and the generated `requirements.txt`
together. The shared setup help also mentions Pipenv for other projects.
This project uses uv throughout. For spaCy use `make check-spacy-pipelines`.
The shared `check-python-installation` target refers to a topic inference
script that is absent from this repository.

For S3-based file processing, the following environment variables need to be set:

```sh
SE_ACCESS_KEY=
SE_SECRET_KEY=
SE_HOST_URL=
```

If your global environment does not contain these variables, you can set them in a local
`.env` file. The `python-dotenv` package is used to read these variables.

```sh
cp env.sample .env
edit .env
```

# Running the pipeline

## Local configuration

Adapt the local paths for the input and output directories in the
`config.local.mk` (see `config.local.sample.mk` for default settings.)

```sh
cp config.local.sample.mk config.local.mk
edit config.local.mk
```

You can also keep multiple run-specific configuration files and select one with
`CFG`:

```sh
make help CFG=configs/config-lingproc-pos-spacy_v3.6.0-multilingual_v1-0-3.mk
```

## Available Make targets

The build process is controlled by the `Makefile`. Main targets include:

```sh
make help                    # show available targets
make setup                   # check tools, configuration and installed models
make newspaper               # process the configured newspaper
make all                     # resync input/output, then process one newspaper
make collection              # process all newspapers
make clean                   # clean build artifacts
make clean-build             # remove all generated files
```

### Input discovery and skipped work

`make newspaper` and the default `make collection` workers synchronize first,
then start processing in a separate Make invocation. Sync operations refresh
their selected S3 scopes on every synchronization, even when a `.last_synced`
marker exists. Unchanged per-file and per-directory stamp timestamps are
preserved. Each refresh makes an S3 listing and metadata requests for matching
objects. Each module retains its existing filters and dangling-stamp policy.

`make processing-target` uses the input stamps already present locally. It
reports the newspaper, selected years, input count, expected output count, and
number of local output files present. An empty input selection fails with the
local pattern and S3 prefix to check. Set `LINGPROC_ALLOW_EMPTY_INPUT=1` only
when an empty selection is intentional. Local output presence does not verify
that the corresponding S3 object still exists.

For manual synchronization, run these commands separately, using the same
`CFG`, `NEWSPAPER`, and any `NEWSPAPER_YEARS` selection:

```sh
make sync-rebuilt CFG=configs/config-lingproc-pos-spacy_v3.6.0-multilingual_v1-0-3.mk NEWSPAPER=BNF/bocfo
make processing-target CFG=configs/config-lingproc-pos-spacy_v3.6.0-multilingual_v1-0-3.mk NEWSPAPER=BNF/bocfo -j 30
```

Collection runs report the selected newspaper-list path and entry count, and
reuse an existing list. To discover newly added newspapers, explicitly replace
the list before running the collection:

```sh
make refresh-newspaper-list CFG=configs/config-lingproc-pos-spacy_v3.6.0-multilingual_v1-0-3.mk
make collection CFG=configs/config-lingproc-pos-spacy_v3.6.0-multilingual_v1-0-3.mk
```

`refresh-newspaper-list` replaces `NEWSPAPERS_TO_PROCESS_FILE`, including a
custom selection file if one is specified. Ordinary collection runs preserve
that file. Failed or empty discovery leaves an existing list intact; an empty
selected list fails before collection workers are launched.

### Lemma Frequency Targets

Lemma frequency computation is implemented as newspaper/language build targets.
For example, `compute-lemma-frequencies-BL/AATA-en` reads all matching
year-level linguistic-processing files below:

```text
s3://<processed-bucket>/lingproc/<run-id>/BL/AATA/
```

and writes one newspaper-level output:

```text
s3://<component-bucket>/lemma-freq/<run-id>/en/BL/AATA.upos-PROPN_NOUN.minlength-2.lemmafreq.json.bz2
```

The build does not track individual S3 newspaper-year files as Make
prerequisites. If a single year file is regenerated or replaced on S3, the
smallest supported recomputation unit is the whole newspaper for that language.
Drain workers and reconcile any outstanding lock before deleting the affected
newspaper-level output. Rerun the language target and refresh the merged file.

The language-level aggregation targets, such as `aggregate-lemma-frequencies-en`,
merge the newspaper-level outputs into a matching `ALL` file, for example
`ALL.upos-PROPN_NOUN.minlength-2.lemmafreq.json.bz2`.

The filename includes the lemma selection criteria. By default,
`LEMMAFREQ_POS_TAGS=PROPN,NOUN` and `LEMMAFREQ_MIN_LENGTH=2` produce the label
`upos-PROPN_NOUN.minlength-2`. If you override these variables, the output
filenames change accordingly, allowing multiple selections to coexist under the
same run and language prefix.

## Processing options

For newspaper processing, several options are available:

```sh
# Process one newspaper from config/local variables
make all NEWSPAPER=BL/WTCH

# Use a run-specific config file
make all CFG=configs/config-lingproc-pos-spacy_v3.6.0-multilingual_v1-0-3.mk

# Control parallelism within one newspaper
make all NEWSPAPER=BL/WTCH NEWSPAPER_JOBS=8 MAX_LOAD=8

# Process a collection with several newspapers in parallel
make collection COLLECTION_JOBS=4 NEWSPAPER_JOBS=2 MAX_LOAD=8
```

The current orchestration is newspaper-based. `NEWSPAPER` selects the newspaper
prefix, `NEWSPAPER_JOBS` controls parallel jobs inside one newspaper, and
`COLLECTION_JOBS` controls how many newspapers are launched concurrently by the
collection target. `MAX_LOAD` limits parallel execution when system load is high.

## Document length filtering and chunking

Each content item is measured as the number of characters in its title plus its
full text. Items outside the configured range are not truncated; they are left
out of the output entirely and counted in the run log statistics:

| Make variable | Script option | Default | Effect |
|---|---|---|---|
| `LINGPROC_MIN_DOC_LENGTH` | `--min-doc-length` | 50 | Shorter items are skipped (`CONTENT-ITEMS-SHORT`) |
| `LINGPROC_MAX_DOC_LENGTH` | `--max-doc-length` | 500000 | Longer items are skipped (`CONTENT-ITEMS-LONG`) |
| `LINGPROC_CHUNK_SIZE` | `--chunk-size` | 50000 | Texts longer than this are processed in chunks; `0` disables chunking |

Chunking keeps spaCy's memory use bounded for long documents. A title or full
text longer than the chunk size is split into chunks of at most that many
characters. Each cut is placed after a newline if one exists in the second half
of the window, otherwise after a sentence-final `.`, `!`, or `?` followed by a
space, otherwise after any space or tab, and only as a last resort at exactly
the chunk size. The chunks are processed separately with `nlp.pipe`, and their
sentences are concatenated into a single `sents` (or `tsents`) list. Token
offsets `o` always refer to the full, unchunked text. Whitespace left alone
at a cut is attached to the following sentence, matching the unchunked output.
The run log statistics count chunking: `TEXTS-CHUNKED` is the number of titles
or full texts that needed more than one chunk, and `CHUNKS-PROCESSED` is the
total number of chunks from those texts. Like the other counters, they appear
only when non-zero.

A cut can change sentence boundaries, tags and lemmas because spaCy sees
less context. An entity spanning a cut is split. A hard cut inside a word
can also change tokenization. The reconstruction check verifies text and
offsets independently of sentence boundaries.

Set the variables on the command line or in a run config, for example:

```sh
make lingproc-target NEWSPAPER=FedGaz/FedGazDe LINGPROC_MAX_DOC_LENGTH=1000000
```

Changing these values does not reprocess existing outputs: Make treats year
files that already exist on S3 as done. To apply new thresholds to existing
data, drain workers, reconcile outstanding locks and remove affected outputs.
Refresh the stamps, reprocess the years and recompute the affected
newspaper/language lemma frequency outputs.

## Output format

The linguistic processing output is newline-delimited JSON, usually compressed
as `.jsonl.bz2`. Each output document contains:

- `ci_id`: content item identifier.
- `ts`: processing timestamp.
- `tsents`: spaCy-processed title sentences. Placeholder titles such as
  `UNTITLED` have `title_status.unknown=true` and an empty `tsents` list.
- `sents`: spaCy-processed full-text sentences.
- `model_id`: spaCy version, model, and active pipeline components.
- `lid_path`: language-identification source, or `default`.
- `lingproc_git`: git version passed into the run.
- `char_count`: characters in title plus full text.
- `min_chars`, `max_chars`: length thresholds used for the run (see
  [Document length filtering and chunking](#document-length-filtering-and-chunking)).
- `title_status`: relationship between title and full text.

Sentence entries contain a language code `lg` and a `tokens` array. Token fields
are compact: `t` is surface text, `p` is UPOS, `o` is character offset, `l` is
lemma when it differs from `t`, and `e` is entity IOB/type when present.

## Validation and tests

After the default uv installation, run these local checks. The recipe tests
simulate S3 replies and need no credentials.

```sh
uv lock --check
uv pip check
.venv/bin/python -m pytest -q test
.venv/bin/python -m py_compile lib/spacy_linguistic_processing.py lib/s3_lemmafreq.py lib/check_lingproc_reconstruction.py
cargo test --manifest-path lemmafreq/Cargo.toml
make help
```

Full pipeline targets usually require S3 credentials and network access. On
macOS, run the Make examples above through `remake` or `gmake`.

### Checking text reconstruction

`lib/check_lingproc_reconstruction.py` checks that the rebuilt texts can be
reconstructed exactly from a lingproc file. The output has no space-after
property; instead, each token's offset `o` points into the rebuilt text, and
spaCy emits all whitespace other than a single space after a token as a token
of its own. The script places every token at its offset, fills the gaps with
single spaces, and requires the result to equal the rebuilt `ft` (for `sents`)
and the title (for `tsents`) exactly. This also verifies the chunked
processing of long texts.

```sh
python lib/check_lingproc_reconstruction.py \
  s3://122-rebuilt-final/FedGaz/FedGazFr/FedGazFr-1850.jsonl.bz2 \
  s3://140-processed-data-sandbox/lingproc/lingproc-pos-spacy_v3.6.0-multilingual_v1-0-4-test-chunking/FedGaz/FedGazFr/FedGazFr-1850.jsonl.bz2
```

Both arguments may be local paths or `s3://` URLs (credentials from `.env`).
The rebuilt and lingproc files must come from the same rebuilt version;
otherwise offsets no longer match. The script prints counters such as
`SENTS-OK`, `SENTS-FAILED`, `TSENTS-OK`, `REBUILT-ITEMS-WITHOUT-LINGPROC`
(items skipped by lingproc, for example too short), and
`SENTS-MISSING-FOR-NONEMPTY-TEXT`. It writes up to `--show N` failing items
(default 10) with their first problems to stderr, and exits with status 1 if
any text fails.

Options:

- `--text-property`: rebuilt full-text property (default: `ft`).
- `--show`: number of failing items to print (default: 10).
- `--allow-edge-whitespace`: accept texts that differ only in leading or
  trailing whitespace not covered by any token (counted as `EDGE-WHITESPACE`).

Both the current lingproc format (`ci_id`, `tokens`) and the older one (`id`,
`tok`) are accepted.

## Command-Line Options for `spacy_linguistic_processing.py`

The `lib/spacy_linguistic_processing.py` script supports several command-line options:

- `--lid`: Path to the language identification file.
- `--language`: Specify a language code to use for all items.
- `-o`, `--output-path`: Path to the output file (default: `out.jsonl`).
- `--min-doc-length`: Minimum document length (title plus full text, in characters) to process (default: 50).
- `--max-doc-length`: Maximum document length (title plus full text, in characters) to process (default: 500000).
- `--chunk-size`: Process texts longer than this many characters in chunks; `0` disables chunking (default: 50000).
- `--validate`: Validate the linguistic annotation JSON against the schema.
- `--text-property`: Specify the JSON property that contains the full text (default: `ft`).
- `--git-version`: Set the git version to include in the output. If not set, the `GIT_VERSION` environment variable is used.
- `--quit-if-s3-output-exists`: Quit if the output file already exists in the specified S3 bucket.
- `--s3-output-path`: S3 path to upload the output file after processing or check if it already exists.
- `--keep-timestamp-only`: After uploading to S3, keep only the timestamp of the local output file for data efficiency.

## Build System Structure

The root `Makefile` reads `config.local.mk` or the file selected with `CFG`.
Shared rules in `cookbook/processing_lingproc.mk` run spaCy, while
`cookbook-repo-addons/lemmafreq.mk` adds the [lemma frequency targets](README-LEMMAFREQ.md).
Use `make help-processing` and `make help-aggregation` for details.

# Uploading to impresso S3 bucket

Ensure that the environment variables `SE_ACCESS_KEY` and `SE_SECRET_KEY` for access to the
S3 impresso infrastructure are set, e.g., by setting them in a local `.env` file.

## Upgrading workers to cookbook v3.0.0

1. Drain old workers and stop any separate WIP cleanup jobs. Update the
   submodule and run `uv sync --locked` on every host. Keep
   `LINGPROC_WIP_ENABLED=1` for overlapping workers.
2. Set `S3_TEST_PREFIX` to a disposable, writable S3 prefix. From the repo root
   run the following probe, which creates and removes a temporary object.

   ```sh
   .venv/bin/python -m impresso_cookbook.manage_s3_wip probe --s3-prefix "${S3_TEST_PREFIX:?set a writable test prefix}"
   ```

3. Stop if conditional writes fail. Otherwise check one newspaper year before
   starting collection workers. Avoid simultaneous unlocked uploads to the same
   paths, including direct script uploads.

The recipe renews its processing lock and checks ownership before publication
and release. Investigate stranded publishing, releasing and legacy markers
before taking action. See the [v3 recovery procedure](cookbook/README.md#rolling-out-ownership-checks).
On transfer failure check `$(BUILD_DIR)/recovery` for saved files. If only the
log failed, retry just the log.

Stamp sync now checks retained local files against S3. A legacy empty
`.log.gz` created with smart-open 6.4 may be treated as a payload and cause
a conflict. Inspect the local and remote files before moving anything.
A fresh `BUILD_DIR` allows a separate sync without disturbing the original.

# Processing Workflow Overview

This overview explains the impresso linguistic preprocessing pipeline, focusing on efficient data processing, distributed scalability, and minimizing interference between machines.

## Key Features

### Data Storage on S3

All input and output data reside on S3, allowing multiple machines to access shared data without conflicts. Processing directly from S3 reduces the need for local storage.

### Local Stamp Files

Local **stamp files** mirror S3 metadata, enabling machines to independently track and manage processing tasks without downloading full datasets. This prevents interference between machines, as builds are verified against S3 before processing starts, ensuring no overwrites or duplicate results.

### Makefile and Build Dependencies

The Makefile orchestrates the pipeline by defining independent targets and dependencies based on stamp files. Each machine maintains its local state, ensuring stateless and conflict-free builds.

### Running Local Commands

Processing scripts operate independently, handling data in a randomized order. Inputs are read from S3, outputs are uploaded back to S3, and no synchronization is required between machines. Additional machines can join or leave without disrupting ongoing tasks.

### Uploading Results to S3

By default, workers skip existing results. The uploader verifies transfers.
Explicit overwrite settings still require ownership when locking is enabled.

### Handling Large Datasets on Small Machines

By leveraging S3 and stamp files, machines with limited storage (e.g., 100GB) can process large datasets efficiently without downloading entire files.

### Parallelization

- **Local Parallelization**: Each machine uses Make's parallel build feature to maximize CPU utilization.
- **Distributed Parallelization**: Machines process separate subsets of data independently (e.g., by newspaper or date range) and coordinate overlapping work through S3 locks.

### Multi-Machine Build Isolation

- **Stateless Processing**: Scripts rely only on S3 and local configurations, avoiding shared state.
- **Custom Configurations**: Each machine uses local configuration files or environment variables to tailor processing behavior.

## Summary

The impresso pipeline ensures scalable, distributed processing by:

- Using **S3 for centralized storage** and avoiding shared local state.
- Leveraging **local stamp files** for machine-specific tracking.
- Defining **independent Makefile targets** for parallel builds.
- Employing **stateless scripts** that operate independently.
- Ensuring **concurrent data handling** through S3’s consistency features.

This architecture supports efficient, isolated builds, enabling multiple machines to process large datasets seamlessly and reliably.

# Release notes

- [v2026.12.12](RELEASE_NOTES_v2026.12.12.md)
  - Install with `uv sync --locked`. Drain old workers before switching to
    cookbook v3.0.0 and its renewable S3 locks.
  - Process long texts in chunks and check reconstruction against rebuilt data.
    The existing run prefixes remain available. Record the selected thresholds
    and chunk size when comparing runs.
  - Read weighted character counts from `char_freqs` in merged lemma results.
- [v2.0.1](RELEASE_NOTES_v2.0.1.md) (tag `v2026.05.04`)
  - feat: add Rust-backed lemma frequency computation from linguistic-processing
    JSONL outputs.
  - feat: add newspaper/language lemma frequency targets and language-level
    aggregation targets.
  - feat: support configurable lemma frequency selections via
    `LEMMAFREQ_POS_TAGS`, `LEMMAFREQ_MIN_LENGTH`, and selection labels in output
    filenames.
  - feat: support German, French, English, and Luxembourgish lemma frequency
    targets.
  - docs: add detailed lemma frequency documentation in `README-LEMMAFREQ.md`.
  - docs: add project-level `AGENT.md` and release process guidance.
  - note: no intentional change to the main linguistic-processing JSONL output
    schema.

- 2024-12-28: v2-0-0
  - feat/fix: Process titles of content items (even if they sometimes are prefixes of the
    full text) and store them in new tsents field.
  - feat: use updated v2 json schema with ci_id as content item id
  - feat: add sampling of processed content items for testing
  - refactor: refactor monolithic Makefile into smaller reusable cookbook parts

- 2024-11-30: v1-0-4
  - note: no change to spaCy pipelines and output content
  - fix: upload to s3 was not compressed. This has been fixed.
  - feat: separate s3 compression script to carefully compress uncompressed files on s3
  - chore: small improvements

- 2024-11-27: v1-0-3
  - chore: improve logging and add length limit for input text

- 2024-11-25: v1-0-1
  - fix: POS tagging of lb was buggy (all tags set to X). This has been fixed.
  - feat: Generate log files for each newspaper/year pair and upload it to s3.
  - feat: Support agreed nameing convention for output files.
  - feat: Process directly from s3 input data, on-the-fly mirroring per newspaper for
    slim builds
  - note: no change to spaCy pipelines apart from lb POS tag mapping

- 2024-04-24: v1-0-0
  - First public release of the impresso linguistic processing pipeline.

  ## About Impresso

### Impresso project

[Impresso - Media Monitoring of the Past](https://impresso-project.ch) is an interdisciplinary research project that aims to develop and consolidate tools for processing and exploring large collections of media archives across modalities, time, languages and national borders. The first project (2017-2021) was funded by the Swiss National Science Foundation under grant No. [CRSII5_173719](http://p3.snf.ch/project-173719) and the second project (2023-2027) by the SNSF under grant No. [CRSII5_213585](https://data.snf.ch/grants/grant/213585) and the Luxembourg National Research Fund under grant No. 17498891.

### Copyright

Copyright (C) 2024 The Impresso team.

### License

This program is provided as open source under the [GNU Affero General Public License](https://github.com/impresso/impresso-pyindexation/blob/master/LICENSE) v3 or later.

---

<p align="center">
  <img src="https://github.com/impresso/impresso.github.io/blob/master/assets/images/3x1--Yellow-Impresso-Black-on-White--transparent.png?raw=true" width="350" alt="Impresso Project Logo"/>
</p>
