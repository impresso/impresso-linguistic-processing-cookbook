# Cookbook v3.0.0 has no switch for the Pipenv, topic-inference and generic
# processing help. Redirect only the outdated topic rules when requested.
# Keep every build recipe and variable in scope even for mixed goal lists.
# aws.mk resolves setup_aws.mk relative to the last entry in MAKEFILE_LIST.
define include_with_project_help
$(if $(filter $(2),$(MAKECMDGOALS)),\
  $(eval MAKEFILE_LIST += $(1))\
  $(eval $(subst $(2)::,.upstream-$(2)::,$(or $(file <$(1)),$(error Cannot read $(1))))),\
  $(eval include $(1)))
endef

help-setup::
	@echo ""
	@echo "PYTHON 3.11 AND MODELS:"
	@echo "  git submodule update --init --recursive   # Pinned cookbook rules and Python package"
	@echo "  git lfs pull                             # Luxembourgish model weights and test inputs"
	@echo "  uv sync --locked                         # Install uv.lock into .venv, including AWS CLI and pytest"
	@echo "  . .venv/bin/activate                     # Use the project Python and CLI tools"
	@echo "  uv pip check                             # Check installed dependency versions"
	@echo "  make check-spacy-pipelines               # Online spaCy compatibility check"
	@echo "  make check-rust-toolchain                # Check rustc and cargo for lemma counting"
	@echo "  make setup-lemmafreq                     # Build the Rust counter"
	@echo "  make help-aws                            # Configure AWS CLI from .env"
	@echo ""
	@echo "DEPENDENCIES:"
	@echo "  make update-requirements                 # Refresh uv.lock and export requirements.txt"
	@echo "  make setup-uv                            # Check uv availability"
	@echo "  make setup-venv-uv                       # Install the runtime export into $(VENV_PATH)"
	@echo "  make sync-venv-uv                        # Match the export exactly, removing extra packages"
	@echo "  make clean-setup                         # Remove lib/__pycache__"

help-aws::
	@echo "AWS CLI:"
	@echo "  uv sync --locked && . .venv/bin/activate"
	@echo "  Set SE_HOST_URL, SE_ACCESS_KEY and SE_SECRET_KEY in .env."
	@echo "  make check-s3-credentials     # Check presence locally, without contacting S3"
	@echo "  make aws-setup                # Create missing .aws/config and .aws/credentials"
	@echo "  make test-aws                 # List the fixed 41-processed-data-staging lingproc prefix"
	@echo ""
	@echo "S3 MOVES (set S3_MV_SRC and S3_MV_DST to the full S3 prefixes):"
	@echo "  make mv-s3-folder-dryrun      # Preview the recursive move"
	@echo "  make mv-s3-folder             # Copy objects and delete the originals"

help-processing::
	@echo "  make processing-target       # Run lingproc from existing local stamps"
	@echo "  make check-lingproc-inputs   # Check the selection without starting workers"
	@echo "  NEWSPAPER=$(NEWSPAPER)  NEWSPAPER_YEARS=$(or $(strip $(NEWSPAPER_YEARS)),all)"
	@echo "  LINGPROC_LANGIDENT_NEEDED=$(LINGPROC_LANGIDENT_NEEDED)  # 0 uses rebuilt language, 1 requires ensemble stamps"
	@echo "  S3_PATH_LINGPROC=$(S3_PATH_LINGPROC)"
	@echo "  Processing uploads to S3. Generic dry-run flags do not suppress these uploads."
	@echo "  Existing results are skipped by default. Enabled locks renew during processing."
	@echo "  UPLOAD_RECOVERY_DIR=$(UPLOAD_RECOVERY_DIR)"

help-sync::
	@echo "LINGPROC STAMPS:"
	@echo "  sync-input refreshes rebuilt and lingproc .jsonl.bz2 stamps."
	@echo "  make sync-langident-final    # Refresh ensemble .jsonl.bz2 and .json stamps separately"
	@echo "  LINGPROC_LANGIDENT_NEEDED=$(LINGPROC_LANGIDENT_NEEDED)  # If 1, sync the ensemble before processing."
	@echo "  Logs (.log.gz) are diagnostics and are excluded from stamp selection."
	@echo "  Run processing-target in a separate Make invocation after sync."
