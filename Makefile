SHELL := /bin/sh
.DEFAULT_GOAL := help

ENV_FILE ?= .env

# Load .env if present (ignores comments and blank lines)
ifneq (,$(wildcard $(ENV_FILE)))
  include $(ENV_FILE)
  export $(shell sed -nE 's/^([A-Za-z_][A-Za-z0-9_]*)=.*/\1/p' $(ENV_FILE))
endif

# Default values when not defined in .env
SBX_POLICY_PRESET ?= balanced
AGENT             ?= <SBX_NAME>

# Discover configured sandboxes from SBX_<NAME>_AGENT in ENV_FILE
CONFIGURED_SANDBOXES := $(shell \
	if [ -f "$(ENV_FILE)" ]; then \
		awk -F= '{ \
			gsub(/\r$$/, ""); \
			key = $$1; \
			gsub(/^[[:space:]]+|[[:space:]]+$$/, "", key); \
			if (key ~ /^SBX_[A-Z0-9_]+_AGENT$$/) { \
				sub(/^SBX_/, "", key); \
				sub(/_AGENT$$/, "", key); \
				print tolower(key); \
			} \
		}' "$(ENV_FILE)"; \
	fi \
)

# Capture optional positional sandbox argument (e.g. "make run claude" or "make run claude-2")
POS_ARGS := $(filter-out help agents check-env policy policy-ls run sbx status $(addprefix run-,$(CONFIGURED_SANDBOXES)) $(addprefix policy-,$(CONFIGURED_SANDBOXES)),$(MAKECMDGOALS))
ifneq (,$(strip $(POS_ARGS)))
  AGENT := $(firstword $(POS_ARGS))
endif

# Accept positional sandbox arguments only when running policy/run targets
ifneq (,$(filter run policy $(addprefix run-,$(CONFIGURED_SANDBOXES)) $(addprefix policy-,$(CONFIGURED_SANDBOXES)),$(MAKECMDGOALS)))
  ifneq (,$(strip $(POS_ARGS)))
    %:
		@:
  endif
endif

.PHONY: help agents check-env policy policy-ls run sbx status $(addprefix run-,$(CONFIGURED_SANDBOXES)) $(addprefix policy-,$(CONFIGURED_SANDBOXES))

##@ [33m] Environment & Policy

agents: ## List configured sandboxes from .env
	@test -f "$(ENV_FILE)" || { echo "Error: $(ENV_FILE) file not found."; exit 1; }
	@awk -F= '{ \
		gsub(/\r$$/, ""); \
		key = $$1; \
		gsub(/^[[:space:]]+|[[:space:]]+$$/, "", key); \
		if (key ~ /^SBX_[A-Z0-9_]+_AGENT$$/) { \
			sub(/^[^=]*=/, ""); \
			gsub(/^[[:space:]]+|[[:space:]]+$$/, ""); \
			gsub(/^["'\'']|["'\'']$$/, ""); \
			sub(/^SBX_/, "", key); \
			sub(/_AGENT$$/, "", key); \
			printf "  %-16s -> %s\n", tolower(key), $$0; \
		} \
	}' "$(ENV_FILE)"

check-env: # Verify .env exists and required variables for SBX_<NAME> are set
	@test -f "$(ENV_FILE)" || { echo "Error: $(ENV_FILE) file not found."; exit 1; }
	@upper=$$(printf '%s' "$(AGENT)" | tr '[:lower:]-' '[:upper:]_'); \
	agent_key="SBX_$${upper}_AGENT"; \
	path_key="SBX_$${upper}_PATH"; \
	agent_val=$$(awk -F= -v k="$$agent_key" '{ \
		gsub(/\r$$/, ""); \
		key = $$1; \
		gsub(/^[[:space:]]+|[[:space:]]+$$/, "", key); \
		if (key == k) { \
			sub(/^[^=]*=/, ""); \
			gsub(/^[[:space:]]+|[[:space:]]+$$/, ""); \
			gsub(/^["'\'']|["'\'']$$/, ""); \
			print; \
			exit; \
		} \
	}' "$(ENV_FILE)"); \
	path_val=$$(awk -F= -v k="$$path_key" '{ \
		gsub(/\r$$/, ""); \
		key = $$1; \
		gsub(/^[[:space:]]+|[[:space:]]+$$/, "", key); \
		if (key == k) { \
			sub(/^[^=]*=/, ""); \
			gsub(/^[[:space:]]+|[[:space:]]+$$/, ""); \
			gsub(/^["'\'']|["'\'']$$/, ""); \
			print; \
			exit; \
		} \
	}' "$(ENV_FILE)"); \
	if [ -z "$$agent_val" ]; then \
		echo "Error: $$agent_key is required in $(ENV_FILE)."; \
		exit 1; \
	fi; \
	if [ -z "$$path_val" ]; then \
		echo "Error: $$path_key is required in $(ENV_FILE)."; \
		exit 1; \
	fi

policy: check-env # Initialize policy and apply network allow rules for sbxs
	@upper=$$(printf '%s' "$(AGENT)" | tr '[:lower:]-' '[:upper:]_'); \
	sbx_name=$$(printf '%s' "$(AGENT)" | tr '[:upper:]_' '[:lower:]-'); \
	sbx policy init "$(SBX_POLICY_PRESET)" >/dev/null 2>&1 || true; \
	awk -F= -v pfx="SBX_$${upper}_ALLOW_NETWORK_" '{ \
		gsub(/\r$$/, ""); \
		key = $$1; \
		gsub(/^[[:space:]]+|[[:space:]]+$$/, "", key); \
		if (key ~ ("^" pfx "[A-Z0-9_]+$$")) { \
			sub(/^[^=]*=/, ""); \
			gsub(/^[[:space:]]+|[[:space:]]+$$/, ""); \
			gsub(/^["'\'']|["'\'']$$/, ""); \
			if ($$0 != "") print $$0; \
		} \
	}' "$(ENV_FILE)" | while IFS= read -r net_target; do \
		sbx policy allow network --sandbox "$$sbx_name" "$$net_target" >/dev/null 2>&1 || sbx policy allow network "$$net_target"; \
	done

policy-ls: ## List active policy rules
	@sbx policy ls

##@ [36m] Agent Execution

sbx: ## Open the sbx interactive interface
	@sbx

run: policy # Launch sandbox named <NAME> using SBX_<NAME>_* configuration
	@upper=$$(printf '%s' "$(AGENT)" | tr '[:lower:]-' '[:upper:]_'); \
	sbx_name=$$(printf '%s' "$(AGENT)" | tr '[:upper:]_' '[:lower:]-'); \
	agent_cmd=$$(awk -F= -v k="SBX_$${upper}_AGENT" '{ \
		gsub(/\r$$/, ""); \
		key = $$1; \
		gsub(/^[[:space:]]+|[[:space:]]+$$/, "", key); \
		if (key == k) { \
			sub(/^[^=]*=/, ""); \
			gsub(/^[[:space:]]+|[[:space:]]+$$/, ""); \
			gsub(/^["'\'']|["'\'']$$/, ""); \
			print; \
			exit; \
		} \
	}' "$(ENV_FILE)"); \
	work_dir=$$(awk -F= -v k="SBX_$${upper}_PATH" '{ \
		gsub(/\r$$/, ""); \
		key = $$1; \
		gsub(/^[[:space:]]+|[[:space:]]+$$/, "", key); \
		if (key == k) { \
			sub(/^[^=]*=/, ""); \
			gsub(/^[[:space:]]+|[[:space:]]+$$/, ""); \
			gsub(/^["'\'']|["'\'']$$/, ""); \
			print; \
			exit; \
		} \
	}' "$(ENV_FILE)"); \
	extra_params=$$(awk -F= -v k="SBX_$${upper}_EXTRA_PARAMS" '{ \
		gsub(/\r$$/, ""); \
		key = $$1; \
		gsub(/^[[:space:]]+|[[:space:]]+$$/, "", key); \
		if (key == k) { \
			sub(/^[^=]*=/, ""); \
			gsub(/^[[:space:]]+|[[:space:]]+$$/, ""); \
			gsub(/^["'\'']|["'\'']$$/, ""); \
			print; \
			exit; \
		} \
	}' "$(ENV_FILE)"); \
	mkdir -p "$$work_dir"; \
	env_args=$$(awk -F= -v pfx="SBX_$${upper}_ENV_" '{ \
		gsub(/\r$$/, ""); \
		key = $$1; \
		gsub(/^[[:space:]]+|[[:space:]]+$$/, "", key); \
		if (key ~ ("^" pfx "[A-Z0-9_]+$$")) { \
			clean_key = substr(key, length(pfx) + 1); \
			sub(/^[^=]*=/, ""); \
			gsub(/^[[:space:]]+|[[:space:]]+$$/, ""); \
			gsub(/^["'\'']|["'\'']$$/, ""); \
			printf " -e %s=\"%s\"", clean_key, $$0; \
		} \
	}' "$(ENV_FILE)"); \
	if [ -n "$$extra_params" ]; then \
		cmd="sbx run$$env_args --name $$sbx_name $$agent_cmd $$work_dir -- $$extra_params"; \
	else \
		cmd="sbx run$$env_args --name $$sbx_name $$agent_cmd $$work_dir"; \
	fi; \
	echo "Running: $$cmd"; \
	eval "$$cmd"

# Generate per-sandbox targets dynamically
define SANDBOX_TARGETS_TEMPLATE
policy-$(1): ## Apply policy for $(1)
	@$$(MAKE) --no-print-directory policy AGENT=$(1)

run-$(1): ## Run $(1) sandbox
	@$$(MAKE) --no-print-directory run AGENT=$(1)
endef

$(foreach a,$(CONFIGURED_SANDBOXES),$(eval $(call SANDBOX_TARGETS_TEMPLATE,$(a))))

status: ## Show sandbox and policy status
	@sbx ls
	@sbx policy ls

##@ [32m] Help

help: ## Display this help message
	@awk -v agents="$(CONFIGURED_SANDBOXES)" ' \
		/^##@ / { \
			line = substr($$0, 5); \
			color = "36"; \
			title = line; \
			if (match(line, /^\[[0-9;]+m\]/)) { \
				color = substr(line, 2, RLENGTH - 3); \
				title = substr(line, RLENGTH + 1); \
				gsub(/^[[:space:]]+/, "", title); \
			} \
			printf "\n\033[%sm%s\033[0m\n", color, title; \
			if (title == "Agent Execution" && agents != "") { \
				n = split(agents, arr, /[[:space:]]+/); \
				for (i = 1; i <= n; i++) { \
					if (arr[i] != "") { \
						printf "  %-18s Launch %s sandbox\n", "run " arr[i], arr[i]; \
					} \
				} \
			} \
			next; \
		} \
		/^[a-zA-Z0-9_-]+:.*?## / { \
			split($$0, parts, ":.*?## "); \
			target = parts[1]; \
			desc = parts[2]; \
			printf "  %-18s %s\n", target, desc; \
		} \
	' $(MAKEFILE_LIST)