#### ENABLE LOGGING FIRST

# Repo-specific lemma frequency tooling.
#
# The cookbook owns generic S3/local orchestration helpers. This add-on owns the
# lemma statistics product and calls the Rust counter through lib/s3_lemmafreq.py.
#
# Build granularity:
# Lemma frequency compute targets are newspaper/language targets. A target such
# as compute-lemma-frequencies-BL/AATA-en reads all matching year-level
# linguistic-processing JSONL files below the newspaper prefix and writes one
# newspaper-level lemma frequency file for that language. Make does not track
# individual S3 newspaper-year inputs as prerequisites here. If one year-level
# input file is replaced on S3, drain workers and reconcile any lock before
# deleting the newspaper-level output and rerunning the target. The whole
# newspaper/language aggregate is recomputed.

PYTHON ?= python3
CARGO ?= cargo
RUSTC ?= rustc

# USER-VARIABLE: LEMMAFREQ_BIN
# Rust binary used for high-performance lemma frequency counting.
LEMMAFREQ_BIN ?= lemmafreq/target/release/aggregate_lemma_frequencies
  $(call log.debug, LEMMAFREQ_BIN)


# VARIABLE: LEMMAFREQ_RUST_SOURCES
# Rust sources and Cargo metadata that should trigger a binary rebuild.
LEMMAFREQ_RUST_SOURCES := lemmafreq/Cargo.toml $(wildcard lemmafreq/Cargo.lock) $(wildcard lemmafreq/*.rs)
  $(call log.debug, LEMMAFREQ_RUST_SOURCES)


# USER-VARIABLE: LEMMAFREQ_POS_TAGS
# POS tags included in lemma frequency aggregation.
LEMMAFREQ_POS_TAGS ?= PROPN,NOUN
  $(call log.debug, LEMMAFREQ_POS_TAGS)


# USER-VARIABLE: LEMMAFREQ_MIN_LENGTH
# Minimum lemma length included in lemma frequency aggregation.
LEMMAFREQ_MIN_LENGTH ?= 2
  $(call log.debug, LEMMAFREQ_MIN_LENGTH)


empty :=
space := $(empty) $(empty)
comma := ,


# VARIABLE: LEMMAFREQ_POS_TAGS_SLUG
# Filesystem-safe POS tag selection used in lemma frequency output filenames.
LEMMAFREQ_POS_TAGS_SLUG := $(subst $(space),_,$(subst $(comma),_,$(strip $(LEMMAFREQ_POS_TAGS))))
  $(call log.debug, LEMMAFREQ_POS_TAGS_SLUG)


# USER-VARIABLE: LEMMAFREQ_SELECTION_LABEL
# Selection label included in lemma frequency output filenames.
LEMMAFREQ_SELECTION_LABEL ?= upos-$(LEMMAFREQ_POS_TAGS_SLUG).minlength-$(LEMMAFREQ_MIN_LENGTH)
  $(call log.debug, LEMMAFREQ_SELECTION_LABEL)


# USER-VARIABLE: LEMMAFREQ_LOGGING_LEVEL
# Logging level for the Python S3/Rust driver.
LEMMAFREQ_LOGGING_LEVEL ?= $(LOGGING_LEVEL)
  $(call log.debug, LEMMAFREQ_LOGGING_LEVEL)


# USER-VARIABLE: LEMMAFREQ_WIP_MAX_AGE
# Maximum age in hours for stale lemma frequency WIP markers.
LEMMAFREQ_WIP_MAX_AGE ?= 2
  $(call log.debug, LEMMAFREQ_WIP_MAX_AGE)


# VARIABLE: S3_LEMMA_FREQS_BASE_PATH
# Base S3 path for lemma frequency files in the component bucket.
S3_LEMMA_FREQS_BASE_PATH := s3://$(S3_BUCKET_LINGPROC_COMPONENT)/lemma-freq/$(RUN_ID_LINGPROC)
  $(call log.debug, S3_LEMMA_FREQS_BASE_PATH)


# VARIABLE: LOCAL_LEMMA_FREQS_BASE_PATH
# Local path for lemma frequency files before upload.
LOCAL_LEMMA_FREQS_BASE_PATH := $(BUILD_DIR)/$(S3_BUCKET_LINGPROC_COMPONENT)/lemma-freq/$(RUN_ID_LINGPROC)
  $(call log.debug, LOCAL_LEMMA_FREQS_BASE_PATH)


lemmafreq_json_path = $(LOCAL_LEMMA_FREQS_BASE_PATH)/$(2)/$(1).$(LEMMAFREQ_SELECTION_LABEL).lemmafreq.json.bz2
lemmafreq_log_path = $(LOCAL_LEMMA_FREQS_BASE_PATH)/$(2)/$(1).$(LEMMAFREQ_SELECTION_LABEL).lemmafreq.log.gz
lemmafreq_s3_json_path = $(S3_LEMMA_FREQS_BASE_PATH)/$(2)/$(1).$(LEMMAFREQ_SELECTION_LABEL).lemmafreq.json.bz2
lemmafreq_s3_log_path = $(S3_LEMMA_FREQS_BASE_PATH)/$(2)/$(1).$(LEMMAFREQ_SELECTION_LABEL).lemmafreq.log.gz


setup:: check-rust-toolchain


# TARGET: check-rust-toolchain
#: Verify that the Rust compiler and Cargo are available for lemma frequency computation
check-rust-toolchain:
	@missing=0; \
	if ! command -v $(RUSTC) >/dev/null 2>&1; then \
		echo "Rust compiler not found: $(RUSTC)"; \
		missing=1; \
	fi; \
	if ! command -v $(CARGO) >/dev/null 2>&1; then \
		echo "Cargo not found: $(CARGO)"; \
		missing=1; \
	fi; \
	if [ $$missing -ne 0 ]; then \
		echo ""; \
		echo "Install the Rust toolchain before running lemma frequency targets."; \
		echo ""; \
		echo "Ubuntu/Debian:"; \
		echo "  sudo apt update"; \
		echo "  sudo apt install -y rustc cargo"; \
		echo ""; \
		echo "macOS/Homebrew:"; \
		echo "  brew update"; \
		echo "  brew install rust"; \
		echo ""; \
		exit 1; \
	fi


$(LEMMAFREQ_BIN): $(LEMMAFREQ_RUST_SOURCES) | check-rust-toolchain
	$(MAKE_SILENCE_RECIPE)$(CARGO) build --release --manifest-path lemmafreq/Cargo.toml


setup-lemmafreq: check-rust-toolchain $(LEMMAFREQ_BIN)


lemmafreq-setup: setup-lemmafreq


# One renewable lock covers the newspaper/language result and its log.
# Keep acquisition, processing, publication and release in the same shell.
define compute_lemma_frequency
@output="$(call lemmafreq_json_path,$(1),$(2))" ; \
log="$(call lemmafreq_log_path,$(1),$(2))" ; \
target="$(call lemmafreq_s3_json_path,$(1),$(2))" ; \
mkdir -p "$$(dirname "$$output")" || exit 1 ; \
export IMPRESSO_WIP_ID ; \
IMPRESSO_WIP_ID=$$($(PYTHON) -m impresso_cookbook.manage_s3_wip acquire \
    --watch-pid $$$$ --s3-target "$$target" --wip-max-age $(LEMMAFREQ_WIP_MAX_AGE) \
    --files "$$output" "$$log") \
    || { status=$$?; case $$status in 2|3) exit 0 ;; *) exit $$status ;; esac; } ; \
status=0 ; \
$(PYTHON) lib/s3_lemmafreq.py compute \
    --s3-prefix s3://$(PATH_LINGPROC_BASE)/$(1) \
    --binary $(LEMMAFREQ_BIN) --language $(2) \
    --pos-tags $(LEMMAFREQ_POS_TAGS) --min-length $(LEMMAFREQ_MIN_LENGTH) \
    --run-id $(RUN_ID_LINGPROC) --newspaper $(1) \
    -o "$$output" --log-file "$$log" --log-level $(LEMMAFREQ_LOGGING_LEVEL) \
&& $(PYTHON) -m impresso_cookbook.local_to_s3 \
    --keep-timestamp-only --set-timestamp --ts-key __file__ \
    "$$output" "$$target" "$$log" "$(call lemmafreq_s3_log_path,$(1),$(2))" \
|| status=$$? ; \
release=0 ; \
$(PYTHON) -m impresso_cookbook.manage_s3_wip release --s3-target "$$target" || release=$$? ; \
if [ "$$status" -ne 0 ]; then exit "$$status"; fi ; exit "$$release"
endef

# PATTERN-RULE: compute-lemma-frequencies-%-de
#: Compute one newspaper's lemma frequencies for the selected language
compute-lemma-frequencies-%-de: $(LEMMAFREQ_BIN)
	$(call compute_lemma_frequency,$*,de)
compute-lemma-frequencies-%-fr: $(LEMMAFREQ_BIN)
	$(call compute_lemma_frequency,$*,fr)
compute-lemma-frequencies-%-en: $(LEMMAFREQ_BIN)
	$(call compute_lemma_frequency,$*,en)
compute-lemma-frequencies-%-lb: $(LEMMAFREQ_BIN)
	$(call compute_lemma_frequency,$*,lb)

# Explicit rules also match newspaper IDs that contain a provider slash.
define compute_lemma_frequency_rule
compute-lemma-frequencies-$(1)-$(2): $(LEMMAFREQ_BIN)
	$$(call compute_lemma_frequency,$(1),$(2))
endef

$(foreach newspaper,$(ALL_NEWSPAPERS),$(foreach language,de fr en lb,$(eval $(call compute_lemma_frequency_rule,$(newspaper),$(language)))))


# PATTERN-RULE: aggregate-lemma-frequencies-%
#: Combine newspaper lemma frequency distributions for a language
# This target merges the newspaper-level outputs for one language into the
# corpus-level ALL.$(LEMMAFREQ_SELECTION_LABEL).lemmafreq.json.bz2 file. It assumes newspaper-level outputs
# have already been computed or deliberately skipped by the S3 preflight.
aggregate-lemma-frequencies-%:
	@mkdir -p $(LOCAL_LEMMA_FREQS_BASE_PATH)/$*
	$(PYTHON) lib/s3_lemmafreq.py merge \
	--s3-prefix $(S3_LEMMA_FREQS_BASE_PATH)/$* \
	--suffix .$(LEMMAFREQ_SELECTION_LABEL).lemmafreq.json.bz2 \
	--language $* \
	--pos-tags $(LEMMAFREQ_POS_TAGS) \
	--min-length $(LEMMAFREQ_MIN_LENGTH) \
	--run-id $(RUN_ID_LINGPROC) \
	-o $(LOCAL_LEMMA_FREQS_BASE_PATH)/$*/ALL.$(LEMMAFREQ_SELECTION_LABEL).lemmafreq.json.bz2 \
	--log-file $(LOCAL_LEMMA_FREQS_BASE_PATH)/$*/ALL.$(LEMMAFREQ_SELECTION_LABEL).lemmafreq.log.gz \
	--log-level $(LEMMAFREQ_LOGGING_LEVEL)
	$(PYTHON) -m impresso_cookbook.local_to_s3 \
	--keep-timestamp-only \
	--set-timestamp \
	--ts-key __file__ \
	$(LOCAL_LEMMA_FREQS_BASE_PATH)/$*/ALL.$(LEMMAFREQ_SELECTION_LABEL).lemmafreq.json.bz2 $(S3_LEMMA_FREQS_BASE_PATH)/$*/ALL.$(LEMMAFREQ_SELECTION_LABEL).lemmafreq.json.bz2 \
	$(LOCAL_LEMMA_FREQS_BASE_PATH)/$*/ALL.$(LEMMAFREQ_SELECTION_LABEL).lemmafreq.log.gz $(S3_LEMMA_FREQS_BASE_PATH)/$*/ALL.$(LEMMAFREQ_SELECTION_LABEL).lemmafreq.log.gz


# TARGET: aggregate-all-lemma-frequencies
#: Merge newspaper lemma frequencies for all supported languages
aggregate-all-lemma-frequencies: aggregate-lemma-frequencies-de aggregate-lemma-frequencies-fr aggregate-lemma-frequencies-en aggregate-lemma-frequencies-lb


# TARGET: aggregate-lemma-frequencies
#: Merge newspaper lemma frequencies for all supported languages
aggregate-lemma-frequencies: aggregate-all-lemma-frequencies


# TARGET: compute-lemma-frequencies-de
#: Compute German lemma frequencies for all newspapers
compute-lemma-frequencies-de: $(foreach newspaper,$(ALL_NEWSPAPERS),compute-lemma-frequencies-$(newspaper)-de)


# TARGET: compute-lemma-frequencies-fr
#: Compute French lemma frequencies for all newspapers
compute-lemma-frequencies-fr: $(foreach newspaper,$(ALL_NEWSPAPERS),compute-lemma-frequencies-$(newspaper)-fr)


# TARGET: compute-lemma-frequencies-en
#: Compute English lemma frequencies for all newspapers
compute-lemma-frequencies-en: $(foreach newspaper,$(ALL_NEWSPAPERS),compute-lemma-frequencies-$(newspaper)-en)


# TARGET: compute-lemma-frequencies-lb
#: Compute Luxembourgish lemma frequencies for all newspapers
compute-lemma-frequencies-lb: $(foreach newspaper,$(ALL_NEWSPAPERS),compute-lemma-frequencies-$(newspaper)-lb)


# TARGET: compute-all-lemma-frequencies
#: Compute lemma frequencies for all supported languages
compute-all-lemma-frequencies: compute-lemma-frequencies-de compute-lemma-frequencies-fr compute-lemma-frequencies-en compute-lemma-frequencies-lb


# TARGET: compute-lemma-frequencies
#: Compute German lemma frequencies by default
compute-lemma-frequencies: compute-lemma-frequencies-de


help-aggregation::
	@echo ""
	@echo "LEMMA FREQUENCIES:"
	@echo "  Selection: $(LEMMAFREQ_SELECTION_LABEL)  Lock timeout: $(LEMMAFREQ_WIP_MAX_AGE) hours since renewal"
	@echo "  $(words $(ALL_NEWSPAPERS)) newspapers from build.d/newspapers.txt (or ALL_NEWSPAPERS)"
	@echo "  Include provider-qualified IDs in the list before starting Make."
	@echo "  make compute-lemma-frequencies-<paper>-<lang> # One newspaper, e.g. BL/AATA-en"
	@echo "  make setup-lemmafreq                    # Build the Rust lemma frequency binary"
	@echo "  make check-rust-toolchain               # Check Rust compiler and Cargo availability"
	@echo "  make compute-lemma-frequencies-de       # Compute German lemma frequencies"
	@echo "  make compute-lemma-frequencies-fr       # Compute French lemma frequencies"
	@echo "  make compute-lemma-frequencies-en       # Compute English lemma frequencies"
	@echo "  make compute-lemma-frequencies-lb       # Compute Luxembourgish lemma frequencies"
	@echo "  make compute-all-lemma-frequencies      # Compute lemma frequencies for all supported languages"
	@echo "  make aggregate-lemma-frequencies-<lang> # Merge de, fr, en or lb after compute jobs finish"
	@echo "  make aggregate-lemma-frequencies        # Merge lemma frequencies for all supported languages"


.PHONY: setup-lemmafreq lemmafreq-setup check-rust-toolchain
.PHONY: compute-lemma-frequencies-de compute-lemma-frequencies-fr compute-lemma-frequencies-en compute-lemma-frequencies-lb
.PHONY: compute-all-lemma-frequencies compute-lemma-frequencies
.PHONY: aggregate-all-lemma-frequencies aggregate-lemma-frequencies
