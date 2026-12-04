.DEFAULT_GOAL := help

ENV_FILE ?= .env

# Load .env variables into Make and exported environment
ifneq (,$(wildcard $(ENV_FILE)))
  include $(ENV_FILE)
  export $(shell sed -nE 's/^([A-Za-z_][A-Za-z0-9_]*)=.*/\1/p' $(ENV_FILE))
endif

SBX_POLICY_PRESET ?= deny-all
AGENT             ?= <SBX_NAME>
SBX_NAME_OVERRIDE ?=

# Auto-discover sandbox agent names from SBX_<NAME>_AGENT entries in $(ENV_FILE)
CONFIGURED_SANDBOXES := $(shell \
	test -f "$(ENV_FILE)" && awk -F= ' \
		{ gsub(/\r$$/, ""); } \
		/^[[:space:]]*#/ || /^[[:space:]]*$$/ { next; } \
		{ \
			k = $$1; \
			gsub(/^[[:space:]]+|[[:space:]]+$$/, "", k); \
			if (k ~ /^SBX_[A-Z0-9_]+_AGENT$$/) { \
				sub(/^SBX_/, "", k); \
				sub(/_AGENT$$/, "", k); \
				printf "%s ", tolower(k); \
			} \
		} \
	' "$(ENV_FILE)" \
)

SBX_TARGETS := help agents stop rm check-env policy-init create run bash sbx status

# Map positional <agent_name> argument to AGENT and ignore unknown positional goals
POS_ARGS := $(filter-out $(SBX_TARGETS),$(MAKECMDGOALS))
ifneq (,$(strip $(POS_ARGS)))
  AGENT := $(firstword $(POS_ARGS))
  ifneq (,$(filter run bash rm,$(MAKECMDGOALS)))
    %:
		@:
  endif
endif

.PHONY: $(SBX_TARGETS)

# Validate AGENT and normalize sandbox names (env uppercase vs CLI lowercase)
define RESOLVE_AGENT
	agent="$(AGENT)"; \
	if [ -z "$$agent" ] || [ "$$agent" = "<SBX_NAME>" ]; then \
		echo "Usage: make <run|bash> <agent_name>"; \
		exit 1; \
	fi; \
	upper=$$(printf '%s' "$$agent" | tr '[:lower:]-' '[:upper:]_'); \
	default_name=$$(printf '%s' "$$agent" | tr '[:upper:]_' '[:lower:]-'); \
	sbx_name="$${SBX_NAME_OVERRIDE:-$$default_name}"
endef

# Retrieve a single trimmed and unquoted variable value from $(ENV_FILE)
define FN_GET_ENV_VAL
	get_env_val() { \
		awk -F= -v target="$$1" ' \
			{ gsub(/\r$$/, ""); } \
			/^[[:space:]]*#/ || /^[[:space:]]*$$/ { next; } \
			{ \
				k = $$1; \
				gsub(/^[[:space:]]+|[[:space:]]+$$/, "", k); \
				if (k == target) { \
					v = substr($$0, index($$0, "=") + 1); \
					gsub(/^[[:space:]]+|[[:space:]]+$$/, "", v); \
					if (length(v) >= 2 && ((substr(v, 1, 1) == "\"" && substr(v, length(v), 1) == "\"") || (substr(v, 1, 1) == "'"'"'" && substr(v, length(v), 1) == "'"'"'"))) { \
						v = substr(v, 2, length(v) - 2); \
					} \
					print v; \
					exit; \
				} \
			} \
		' "$(ENV_FILE)"; \
	}
endef

# Retrieve non-empty entries matching a key prefix (inc=1 outputs SUFFIX=VALUE, inc=0 outputs VALUE)
define FN_GET_ENV_PREFIX
	get_env_prefix() { \
		awk -F= -v pfx="$$1" -v inc="$$2" ' \
			{ gsub(/\r$$/, ""); } \
			/^[[:space:]]*#/ || /^[[:space:]]*$$/ { next; } \
			{ \
				k = $$1; \
				gsub(/^[[:space:]]+|[[:space:]]+$$/, "", k); \
				if (k ~ ("^" pfx "[A-Z0-9_]+$$")) { \
					v = substr($$0, index($$0, "=") + 1); \
					gsub(/^[[:space:]]+|[[:space:]]+$$/, "", v); \
					if (length(v) >= 2 && ((substr(v, 1, 1) == "\"" && substr(v, length(v), 1) == "\"") || (substr(v, 1, 1) == "'"'"'" && substr(v, length(v), 1) == "'"'"'"))) { \
						v = substr(v, 2, length(v) - 2); \
					} \
					if (v != "") { \
						if (inc == 1) printf "%s=%s\n", substr(k, length(pfx) + 1), v; \
						else printf "%s\n", v; \
					} \
				} \
			} \
		' "$(ENV_FILE)"; \
	}
endef

##@ [33m] Environment & Policy

agents: ## List configured sandboxes from .env
	@test -f "$(ENV_FILE)" || { echo "Error: $(ENV_FILE) file not found."; exit 1; }
	@$(FN_GET_ENV_VAL); \
	$(FN_GET_ENV_PREFIX); \
	printf "\n"; \
	i=0; \
	for a in $(CONFIGURED_SANDBOXES); do \
		[ "$$i" -gt 0 ] && printf "\n"; \
		i=$$((i + 1)); \
		upper=$$(printf '%s' "$$a" | tr '[:lower:]-' '[:upper:]_'); \
		agent_cmd=$$(get_env_val "SBX_$${upper}_AGENT"); \
		work_dir=$$(get_env_val "SBX_$${upper}_PATH"); \
		disk_size=$$(get_env_val "SBX_$${upper}_DISK_SIZE"); \
		docker_size=$$(get_env_val "SBX_$${upper}_DOCKER_SIZE"); \
		extra_params=$$(get_env_val "SBX_$${upper}_EXTRA_PARAMS"); \
		envs=$$(get_env_prefix "SBX_$${upper}_ENV_" 1); \
		mounts=$$(get_env_prefix "SBX_$${upper}_MOUNT_" 0); \
		ports=$$(get_env_prefix "SBX_$${upper}_PORT_" 0); \
		nets=$$(get_env_prefix "SBX_$${upper}_ALLOW_NETWORK_" 0); \
		printf "  \033[1;34m[%s]\033[0m\n" "$$a"; \
		[ -n "$$agent_cmd" ]    && printf "    %-18s %s\n" "agent:" "$$agent_cmd"; \
		[ -n "$$work_dir" ]     && printf "    %-18s %s\n" "path:" "$$work_dir"; \
		[ -n "$$disk_size" ]    && printf "    %-18s %s\n" "disk_size:" "$$disk_size"; \
		[ -n "$$docker_size" ]  && printf "    %-18s %s\n" "docker_size:" "$$docker_size"; \
		[ -n "$$extra_params" ] && printf "    %-18s %s\n" "extra_params:" "$$extra_params"; \
		if [ -n "$$envs" ]; then \
			printf "    %-18s\n" "env:"; \
			printf '%s\n' "$$envs" | sed 's/^/      - /'; \
		fi; \
		if [ -n "$$mounts" ]; then \
			printf "    %-18s\n" "mount:"; \
			printf '%s\n' "$$mounts" | sed 's/^/      - /'; \
		fi; \
		if [ -n "$$ports" ]; then \
			printf "    %-18s\n" "port:"; \
			printf '%s\n' "$$ports" | sed 's/^/      - /'; \
		fi; \
		if [ -n "$$nets" ]; then \
			printf "    %-18s\n" "network:"; \
			printf '%s\n' "$$nets" | sed 's/^/      - /'; \
		fi; \
	done; \
	printf "\n"

status: ## Show sandbox and policy status
	@sbx ls
	@sbx policy ls

rm: ## Remove configured sandboxes (or one target: make rm <name>)
	@if [ -n "$(AGENT)" ] && [ "$(AGENT)" != "<SBX_NAME>" ]; then \
		default_name=$$(printf '%s' "$(AGENT)" | tr '[:upper:]_' '[:lower:]-'); \
		target_name="$${SBX_NAME_OVERRIDE:-$$default_name}"; \
		echo "Removing sandbox: $$target_name"; \
		sbx rm "$$target_name"; \
	else \
		for a in $(CONFIGURED_SANDBOXES); do \
			default_name=$$(printf '%s' "$$a" | tr '[:upper:]_' '[:lower:]-'); \
			target_name="$${SBX_NAME_OVERRIDE:-$$default_name}"; \
			echo "Removing sandbox: $$target_name"; \
			sbx rm "$$target_name" || true; \
		done; \
	fi

check-env: # Verify .env presence and required AGENT/PATH settings for the target sandbox
	@test -f "$(ENV_FILE)" || { echo "Error: $(ENV_FILE) file not found."; exit 1; }
	@$(RESOLVE_AGENT); \
	$(FN_GET_ENV_VAL); \
	for suffix in AGENT PATH; do \
		var_name="SBX_$${upper}_$${suffix}"; \
		val=$$(get_env_val "$$var_name"); \
		if [ -z "$$val" ]; then \
			echo "Error: $$var_name is required in $(ENV_FILE)."; \
			exit 1; \
		fi; \
	done

policy-init: check-env # Initialize policy preset and apply sandbox network allow rules
	@$(RESOLVE_AGENT); \
	$(FN_GET_ENV_PREFIX); \
	sbx policy init "$(SBX_POLICY_PRESET)" >/dev/null 2>&1 || true; \
	get_env_prefix "SBX_$${upper}_ALLOW_NETWORK_" 0 | while IFS= read -r net_target; do \
		sbx policy allow network --sandbox "$$sbx_name" "$$net_target" >/dev/null 2>&1 || sbx policy allow network "$$net_target"; \
	done

# Create sandbox if absent using configured env vars, disk sizes, and host mounts
create: policy-init
	@$(RESOLVE_AGENT); \
	if sbx ls 2>/dev/null | awk '{print $$1}' | grep -qx "$$sbx_name"; then \
		exit 0; \
	fi; \
	$(FN_GET_ENV_VAL); \
	$(FN_GET_ENV_PREFIX); \
	agent_cmd=$$(get_env_val "SBX_$${upper}_AGENT"); \
	work_dir=$$(get_env_val "SBX_$${upper}_PATH"); \
	disk_size=$$(get_env_val "SBX_$${upper}_DISK_SIZE"); \
	docker_size=$$(get_env_val "SBX_$${upper}_DOCKER_SIZE"); \
	tmp_env=$$(mktemp); \
	tmp_mnt=$$(mktemp); \
	trap 'rm -f "$$tmp_env" "$$tmp_mnt"' EXIT; \
	get_env_prefix "SBX_$${upper}_ENV_" 1 > "$$tmp_env"; \
	get_env_prefix "SBX_$${upper}_MOUNT_" 0 > "$$tmp_mnt"; \
	set -- sbx create; \
	while IFS= read -r kv; do \
		[ -n "$$kv" ] && set -- "$$@" -e "$$kv"; \
	done < "$$tmp_env"; \
	root_size_override=""; \
	docker_size_override=""; \
	[ -n "$$disk_size" ] && root_size_override=$$(printf '%s' "$$disk_size" | tr '[:upper:]' '[:lower:]'); \
	[ -n "$$docker_size" ] && docker_size_override=$$(printf '%s' "$$docker_size" | tr '[:upper:]' '[:lower:]'); \
	mkdir -p "$$work_dir"; \
	set -- "$$@" --name "$$sbx_name" "$$agent_cmd" "$$work_dir"; \
	while IFS=: read -r host_p cont_p rest; do \
		[ -n "$$host_p" ] && [ -n "$$cont_p" ] || continue; \
		mkdir -p "$$host_p"; \
		abs_host_p=$$(cd "$$host_p" 2>/dev/null && pwd || printf '%s' "$$host_p"); \
		if [ -n "$$rest" ]; then \
			set -- "$$@" "$${abs_host_p}:$${cont_p}:$${rest}"; \
		else \
			set -- "$$@" "$${abs_host_p}:$${cont_p}"; \
		fi; \
	done < "$$tmp_mnt"; \
	printf "Creating:"; \
	[ -n "$$root_size_override" ] && printf " DOCKER_SANDBOXES_ROOT_SIZE=%s" "$$root_size_override"; \
	[ -n "$$docker_size_override" ] && printf " DOCKER_SANDBOXES_DOCKER_SIZE=%s" "$$docker_size_override"; \
	for arg in "$$@"; do \
		escaped=$$(printf '%s' "$$arg" | sed "s/'/'\\\\''/g"); \
		printf " '%s'" "$$escaped"; \
	done; \
	printf "\n"; \
	if [ -n "$$root_size_override" ] && [ -n "$$docker_size_override" ]; then \
		DOCKER_SANDBOXES_ROOT_SIZE="$$root_size_override" DOCKER_SANDBOXES_DOCKER_SIZE="$$docker_size_override" "$$@"; \
	elif [ -n "$$root_size_override" ]; then \
		DOCKER_SANDBOXES_ROOT_SIZE="$$root_size_override" "$$@"; \
	elif [ -n "$$docker_size_override" ]; then \
		DOCKER_SANDBOXES_DOCKER_SIZE="$$docker_size_override" "$$@"; \
	else \
		"$$@"; \
	fi

##@ [36m] Agent Execution

stop: ## Stop all configured sandboxes
	@for a in $(CONFIGURED_SANDBOXES); do \
		default_name=$$(printf '%s' "$$a" | tr '[:upper:]_' '[:lower:]-'); \
		target_name="$${SBX_NAME_OVERRIDE:-$$default_name}"; \
		echo "Stopping sandbox: $$target_name"; \
		sbx stop "$$target_name" >/dev/null 2>&1 || true; \
	done

sbx: ## Open the sbx interactive interface
	@sbx

run: # Start or attach to sandbox using SBX_<NAME>_* settings and publish configured ports
	@$(RESOLVE_AGENT); \
	$(MAKE) --no-print-directory create AGENT="$$agent"; \
	$(FN_GET_ENV_VAL); \
	$(FN_GET_ENV_PREFIX); \
	agent_cmd=$$(get_env_val "SBX_$${upper}_AGENT"); \
	work_dir=$$(get_env_val "SBX_$${upper}_PATH"); \
	extra_params=$$(get_env_val "SBX_$${upper}_EXTRA_PARAMS"); \
	tmp_env=$$(mktemp); \
	tmp_ports=$$(mktemp); \
	trap 'rm -f "$$tmp_env" "$$tmp_ports"' EXIT; \
	get_env_prefix "SBX_$${upper}_ENV_" 1 > "$$tmp_env"; \
	get_env_prefix "SBX_$${upper}_PORT_" 0 > "$$tmp_ports"; \
	set -- sbx run; \
	while IFS= read -r kv; do \
		[ -n "$$kv" ] && set -- "$$@" -e "$$kv"; \
	done < "$$tmp_env"; \
	set -- "$$@" --name "$$sbx_name" "$$agent_cmd" "$$work_dir"; \
	if [ -n "$$extra_params" ]; then \
		set -- "$$@" --; \
		for tok in $$extra_params; do \
			set -- "$$@" "$$tok"; \
		done; \
	fi; \
	printf "Running:"; \
	for arg in "$$@"; do \
		escaped=$$(printf '%s' "$$arg" | sed "s/'/'\\\\''/g"); \
		printf " '%s'" "$$escaped"; \
	done; \
	printf "\n"; \
	"$$@"; \
	while IFS= read -r port_spec; do \
		[ -n "$$port_spec" ] || continue; \
		sbx port publish "$$sbx_name" "$$port_spec" >/dev/null 2>&1 || true; \
	done < "$$tmp_ports"

bash: # Open a login bash shell in the target sandbox without running the agent
	@$(RESOLVE_AGENT); \
	$(MAKE) --no-print-directory create AGENT="$$agent"; \
	$(FN_GET_ENV_PREFIX); \
	get_env_prefix "SBX_$${upper}_PORT_" 0 | while IFS= read -r port_spec; do \
		[ -n "$$port_spec" ] || continue; \
		sbx port publish "$$sbx_name" "$$port_spec" >/dev/null 2>&1 || true; \
	done; \
	sbx exec -it "$$sbx_name" bash -l

##@ [32m] Help

help: ## Display this help message
	@awk -v agents="$(CONFIGURED_SANDBOXES)" ' \
		/^##@ / { \
			line = substr($$0, 5); \
			color = "36"; \
			sec_title = line; \
			if (match(line, /^\[[0-9;]+m\]/)) { \
				color = substr(line, 2, RLENGTH - 3); \
				sec_title = substr(line, RLENGTH + 1); \
				gsub(/^[[:space:]]+/, "", sec_title); \
			} \
			printf "\n\033[%sm%s\033[0m\n", color, sec_title; \
			next; \
		} \
		/^[a-zA-Z0-9_-]+:.*?## / { \
			split($$0, parts, ":.*?## "); \
			printf "  %-18s %s\n", parts[1], parts[2]; \
			if (parts[1] == "sbx" && sec_title == "Agent Execution" && agents != "") { \
				n = split(agents, arr, /[[:space:]]+/); \
				for (i = 1; i <= n; i++) { \
					if (arr[i] != "") { \
						printf "\n  \033[1;34m[%s]\033[0m\n", arr[i]; \
						printf "    %-18s Launch %s sandbox\n", "run " arr[i], arr[i]; \
						printf "    %-18s Open bash in %s sandbox\n", "bash " arr[i], arr[i]; \
					} \
				} \
			} \
		} \
	' $(MAKEFILE_LIST)