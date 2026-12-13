# Rules for prototype builders

1. Build from [the specification](milestone-0/specification.md) and [the docs](docs/). Put everything for one prototype in `prototypes/<stack>/`.
2. Do not change anything in `milestone-0/`. If the specification seems wrong or unclear, stop and ask the owner. A change affects all four prototypes.
3. Do not read another prototype, or look outside this repository for a solution. The checker the specification mentions is withheld on purpose, as are the evaluator's tasks.
4. Work on a short-lived branch named `agent/<topic>`. A person merges into `main`.
5. Run `python tools/demo.py setup` first. Compare your logs with `python tools/demo.py compare <folder>` before calling battle rules finished.
6. Record what you tested, what failed and what you could not test. Never describe untested hardware as working.
7. Keep every asset's source and permission on record. Never commit passwords, keys or personal details.
8. Ask before adding a paid service or a dependency with an unclear licence.
