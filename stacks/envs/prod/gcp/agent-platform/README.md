# Agent Platform (shared egress governance)

Generic, shared layer on the Gemini Enterprise Agent Platform: one **egress Agent Gateway** (agent to anywhere), its **IAP authorization extension and policy**, and **Agent Registry** entries. It knows nothing about any workbench's internals.

| Owner | What |
|---|---|
| This stack (managed infrastructure) | Gateway `agent-egress-gw`, extension `agent-egress-ext`, policy `agent-egress-pol`, the reconcile and teardown scripts |
| Each workbench | Its agent (Agent Runtime engine) and its MCP endpoint. It declares them in `agents.json` under its own short prefix (`wb5`, `wb1`) |

`agents.json` is the contract. Per workbench: `prefix`, `base_url`, optional `engine` (changes on every engine redeploy, so the workbench PR updates it), and `entries` (registry entries; `kind: mcp` needs a toolspec file under `toolspecs/`, max 150 KB).

```bash
stacks/envs/prod/gcp/agent-platform/apply.sh                      # create what is missing; a new extension starts in DRY_RUN
stacks/envs/prod/gcp/agent-platform/apply.sh --only wb5 --bind    # also attach that workbench's engine (archives earlier revisions), then redeploy the engine
stacks/envs/prod/gcp/agent-platform/apply.sh --enforce            # block everything not registered, for every bound agent (about a minute to take effect)
stacks/envs/prod/gcp/agent-platform/teardown.sh wb5               # remove one workbench's entries and access policy
```

Why scripts and not Terraform: the Agent Gateway resource exists only in `google-nightly`, and IAM access policies are not in the provider yet. Move it to Terraform when they reach `google`/`google-beta`.

- Needs gcloud as a project owner. CI's service account is state-only and cannot run it.
- The extension mode is gateway-wide. Enforcing blocks every bound agent, so bind and test a new agent in DRY_RUN first, then enforce.
- A workbench's access policy allows only that agent's own registered destinations plus the runtime's Google hosts. Registering an entry does not let other agents use it.
- Binding is permanent for earlier engine revisions, and the first call after binding fails TLS until the engine is redeployed.
- Gateway enforcement lags about a minute after any registry change; wait before testing.

## Mode and migration
- `gateway.mode` in `agents.json` (`enforce` or `dry-run`) is the declared mode. Live is `enforce`. A new agent should be bound and tested while the mode is `dry-run`, then the mode is changed in a PR and `apply.sh` re-run.
- Moving to a differently named gateway (as WB5 did from `afi-p2p-gw` to `agent-egress-gw`): only one egress gateway is allowed per project, so the order is: delete the old registry entries (URLs must be unique), unbind the engine (PATCH `spec.deploymentSpec.agentGatewayConfig` to `{}`), delete the old access policy and binding, authz policy, extension and gateway, then `apply.sh --only <id> --bind`, then redeploy the engine with `--update`.
