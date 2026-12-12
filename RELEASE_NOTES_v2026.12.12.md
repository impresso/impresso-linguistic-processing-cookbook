# Linguistic processing cookbook v2026.12.12

This repository snapshot covers changes since `v2026.05.04`. It adds chunked
processing for long texts and weighted character counts to the corpus merge.
It also moves installation to uv and adopts the shared Make cookbook v3.0.0
(`28040a9`). **Drain old workers before upgrading.** The upload and lock
interfaces changed together.

## Output compatibility and provenance

The linguistic JSONL keys and bundled Luxembourgish model are unchanged.
Processing now accepts longer items. Sentence boundaries and linguistic
annotations can change at chunk cuts. The merged lemma JSON gains one field.
Consumers that reject unknown keys should allow `char_freqs`.

The date tag identifies the code snapshot. Existing S3 destinations remain
selectable and this release does not rewrite any collection.

| Configuration | Run suffix | Minimum | Maximum | Chunk size |
|---|---|---:|---:|---:|
| Shared defaults | `v2-0-0` | 50 | 500,000 | 50,000 |
| Production multilingual config | `v1-0-3` | 5 | 1,000,000 | 50,000 |
| FedGaz chunking test | `v1-0-4-test-chunking` | 50 | 500,000 | 50,000 |

The default run ID is `lingproc-pos-spacy_v3.6.0-multilingual_v2-0-0`.
The [production config](configs/config-lingproc-pos-spacy_v3.6.0-multilingual_v1-0-3.mk)
retains its historical suffix. The [FedGaz test](configs/config-lingproc-test-fedgaz-1840-1880.mk)
uses a separate path. Local overrides can change these values. Capture the
config and chunk size with the run records. Each output carries `lingproc_git`,
`model_id`, `min_chars` and `max_chars`, but no chunk size.

Existing S3 results are skipped by default. For comparisons or a new uniform
processing policy, choose a distinct `RUN_VERSION_LINGPROC` before processing.
Reusing an old prefix can mix years processed with different thresholds.
No collection was reprocessed during release preparation.

## Linguistic processing

- Document selection counts title and full text together. The script's
  previous upper limit was 50,000 characters. Items outside the configured
  range are skipped in full. Logs count short and long items separately.
- Chunking applies to the title and body independently. The splitter prefers
  newlines, sentence ends and whitespace. A hard cut can divide a token.
  Offsets refer to the original title or body. A cut can split an entity
  or change the model context. Set `LINGPROC_CHUNK_SIZE=0` to disable splitting
  without changing the document selection limits.
- `TEXTS-CHUNKED` counts split texts and `CHUNKS-PROCESSED` counts their
  chunks. [Check reconstruction](README.md#checking-text-reconstruction)
  against the same rebuilt source to detect lost characters or bad offsets.
  Exact reconstruction alone cannot establish identical sentence boundaries.
- The ID lookup tries `ci_id`, then `ci_ref`, then `id`. An item with a
  usable earlier identifier no longer requires the fallback key.

## Lemma frequencies

The wrapped language-level `ALL` result now includes `char_freqs`. Each
occurrence of a character contributes the lemma's frequency. For example,
three occurrences of `see` contribute three counts of `s` and six of `e`.
Newspaper results and raw merge output retain their previous shapes.

To obtain the new field from unchanged newspaper files, rerun the language
merge into a writable destination where the output can be published.
If a year changes, recompute the entire affected newspaper/language aggregate
before merging. Drain workers and reconcile any outstanding lock before
retiring an obsolete result. Only one worker should run a given corpus merge.
See the [lemma frequency guide](README-LEMMAFREQ.md).

## Installation and worker rollout

1. Stop old workers and independent lock cleanup jobs. Check out the release
   on every host and run these commands from the repository root with uv installed.

   ```sh
   git submodule update --init --recursive
   uv sync --locked
   uv pip check
   source .venv/bin/activate
   make check-python-env
   ```

   Use GNU Make (`remake` or `gmake` on macOS). Python remains on 3.11.
   The editable package comes from the pinned submodule. boto3 and botocore
   are both 1.43.117. spaCy remains at 3.6.1 with the 3.6.0 model wheels.
   Pipenv files have been retired. Use `make update-requirements` after
   intentional dependency changes to refresh `uv.lock` and `requirements.txt`.

2. Update custom upload recipes. Acquire a renewable lock with
   `impresso_cookbook.manage_s3_wip acquire --watch-pid`, export the returned
   `IMPRESSO_WIP_ID` in the same shell, upload the protected result first
   and release with that ID on success or handled failure. The uploader's
   old `--create-wip` and `--remove-wip` options are gone. Acquisition codes
   2 and 3 mean an existing result or a busy target. Other errors fail the job.
   The newspaper lemma rules now follow this protocol for all four languages.

3. Run the [endpoint probe](README.md#upgrading-workers-to-cookbook-v300)
   on a disposable writable prefix. Stop if conditional writes fail. Check
   one newspaper year, its log and its stamps before expanding the run.
   Keep locking enabled wherever workers can overlap. Inspect stranded legacy,
   publishing or releasing markers individually. Age alone cannot establish
   that removal is safe. Check `$(BUILD_DIR)/recovery` after upload failures.

4. Check the selected newspaper list. A collection reuses an existing list.
   `make refresh-newspaper-list` replaces the selected file, including custom
   lists. Synchronization refreshes S3 listings and checks retained payloads
   for conflicts. Run sync and processing separately when invoking them manually
   so Make sees the refreshed inputs. See [input discovery](README.md#input-discovery-and-skipped-work).

## Verification and known issues

- A clean locked uv install, dependency checks, Python compilation, Make help
  and dry runs passed. The four installed spaCy models and the bundled
  Luxembourgish model each processed a local sample.
- The first ten HRV 1801 fixture records were processed with German forced
  and a 500-character test chunk size. One record was too short. Seven texts
  were chunked. All nine bodies and five annotated titles reconstructed
  exactly. Four placeholder titles had `title_status.unknown` and empty
  `tsents`. Compared with chunking disabled, all nine bodies had identical
  token texts and offsets, but three had different sentence counts.
- All 14 local Make recipe tests and five Rust tests passed. The German
  lemma fixture produced five tokens and four distinct lemmas. The merge
  counted 14 distinct characters.
- The shared suite reported 102 passes, one skip and one failure in
  `test_named_legacy_gzip_marker_is_preserved`. With smart-open 6.4, an
  empty named gzip log can fail v3's marker recognition and trigger a remote
  payload comparison. Inspect conflicts before moving local files. A fresh
  build directory isolates a new sync. spaCy 3.6.1 requires smart-open below 7.
- Live S3 locking, publication and collection runs were not tested here.
  Endpoint validation and a one-year trial remain rollout steps.
