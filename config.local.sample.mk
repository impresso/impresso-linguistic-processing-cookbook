# Copy to config.local.mk for local runs. The sandbox is writable S3 storage.
# Inspect paths with make help-path-variables before starting a worker.
LOGGING_LEVEL ?= INFO
BUILD_DIR ?= build.d
NEWSPAPER_HAS_PROVIDER ?= 1
NEWSPAPER ?= BNL/actionfem
NEWSPAPERS_TO_PROCESS_FILE ?= $(BUILD_DIR)/newspapers.txt
NEWSPAPER_YEAR_SORTING ?= shuf

# Use the language on each rebuilt item, as in the production config.
# For separate language predictions, set this to 1 and run
# make sync-langident-final for the same newspaper before processing.
S3_BUCKET_REBUILT ?= 122-rebuilt-final
S3_PREFIX_NEWSPAPERS_TO_PROCESS_BUCKET ?= $(S3_BUCKET_REBUILT)
LINGPROC_LANGIDENT_NEEDED ?= 0
S3_BUCKET_LANGIDENT ?= 140-processed-data-sandbox
RUN_VERSION_LANGIDENT ?= v2-0-2

# The cookbook derives all local and S3 paths from these settings.
S3_BUCKET_LINGPROC ?= 140-processed-data-sandbox
TASK_LINGPROC ?= pos
MODEL_ID_LINGPROC ?= spacy_v3.6.0-multilingual
RUN_VERSION_LINGPROC ?= v2-0-0

# Existing outputs are skipped by default. Keep locking on for shared runs.
LINGPROC_WIP_ENABLED ?= 1
LINGPROC_WIP_MAX_AGE ?= 1
COLLECTION_JOBS ?= 1
NEWSPAPER_JOBS ?= 1
