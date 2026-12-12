# Makefile for linguistic processing for newspapers
# Read the README.md for more information on how to use this Makefile.
# Or run `make` for online help.

# Load our make logging functions
include cookbook/log.mk

# Load the extensible help targets before local and shared setup.
include cookbook/help.mk

# Local config files use EMPTY to request unsilenced recipes.
EMPTY :=

# USER-VARIABLE: CONFIG_LOCAL_MAKE
# Defines the name of the local configuration file to include.
#
# This file is used to override default settings and provide local configuration. If a
# file with this name exists in the current directory, it will be included. If the file
# does not exist, it will be silently ignored. Never add the file called config.local.mk
# to the repository! If you have stored config files in the repository set the
# CONFIG_LOCAL_MAKE variable to a different name.
CONFIG_LOCAL_MAKE ?= config.local.mk
ifdef CFG
  CONFIG_LOCAL_MAKE := $(CFG)
endif
  $(call log.info, CONFIG_LOCAL_MAKE)
# Load local config if it exists (ignore silently if it does not exists)
-include $(CONFIG_LOCAL_MAKE)


# Now we can use the logging function to show the current logging level
  $(call log.info, LOGGING_LEVEL)

# v3 exports UPLOAD_RECOVERY_DIR before setup.mk supplies this default.
BUILD_DIR ?= build.d

# Set shared make options before loading processing rules.
include cookbook/make_settings.mk

.DEFAULT_GOAL := help

# TARGET: update-requirements
#: Update requirements.txt from pyproject.toml and uv.lock
update-requirements: setup-pip-requirements

.PHONY: update-requirements

###
# INCLUDES AND CONFIGURATION FILES
#------------------------------------------------------------------------------

# Load general setup
include cookbook/setup.mk
include cookbook-repo-addons/help_lingproc.mk
$(call include_with_project_help,cookbook/setup_python.mk,help-setup)
$(call include_with_project_help,cookbook/setup_lingproc.mk,help-setup)
# aws.mk normally includes setup_aws.mk itself. Load it first only when
# replacing its legacy setup help (the fragment has an include guard).
ifneq ($(filter help-setup,$(MAKECMDGOALS)),)
$(call include_with_project_help,cookbook/setup_aws.mk,help-setup)
endif
$(call include_with_project_help,cookbook/aws.mk,help-aws)

# Load newspaper list configuration and processing rules
include cookbook/newspaper_list.mk

# Load input path definitions for rebuilt content
include cookbook/paths_rebuilt.mk

# Load input path definitions for canonical content (defines CANONICAL_PATH_SEGMENT)
# Only needed when USE_CANONICAL=1, which paths_langident.mk relies on below.
ifeq ($(value USE_CANONICAL),1)
include cookbook/paths_canonical.mk
endif

# Load input path definitions for language identification
include cookbook/paths_langident.mk

# Load output path definitions for linguistic processing
include cookbook/paths_lingproc.mk 



###
# MAIN TARGETS
#------------------------------------------------------------------------------

include cookbook/main_targets.mk

###
# SYNCHRONIZATION TARGETS
#------------------------------------------------------------------------------

include cookbook/sync.mk

# Include synchronization rules for rebuilt content
include cookbook/sync_rebuilt.mk

# Include synchronization rules for langident content
include cookbook/sync_langident.mk

# Include synchronization rules for linguistic processing output
include cookbook/sync_lingproc.mk

# Include cleanup rules
include cookbook/clean.mk


###
# PROCESSING TARGETS
#------------------------------------------------------------------------------
# General processing options
$(call include_with_project_help,cookbook/processing.mk,help-processing)

# Include main linguistic processing rules
include cookbook/processing_lingproc.mk

# Include aggregation rules for linguistic processing
include cookbook/aggregators_lingproc.mk

###
# FINAL DECLARATIONS AND UTILITIES
#------------------------------------------------------------------------------


# Include path conversion utilities
include cookbook/local_to_s3.mk

# Include testing and inspection utilities
include cookbook-repo-addons/test_eyeball_lingproc.mk

# lemmafreq tooling
include cookbook-repo-addons/lemmafreq.mk
