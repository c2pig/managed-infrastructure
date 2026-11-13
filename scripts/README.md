# Scripts

Optional automation for inventory and codegen. **Empty by design** until import work starts.

Planned use (documentation only):

| Script (future) | Purpose |
|-----------------|---------|
| `inventory/` | Wrappers around cloud CLIs → CSV matching `docs/inventory-template.csv` |
| `codegen/` | Run cf-terraforming / terraformer into gitignored `imports/raw/` |

Keep scripts thin; Terraform remains the source of truth after curation.
