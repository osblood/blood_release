# Public GitHub Publish Checklist (Held Pending Approval)

Track: https://forge.ourworld.tf/blood_code/blood_home/issues/7

- [x] Minimal bundle scope defined (`blood_lib`, `blood_oschema`, `blood_lab`, `blood_office`, `blood_planner`, `blood_communicator`, `blood_foundry`, `blood_navigator`)
- [x] Hard OpenRouter-only boundary enforced (`OPENROUTER_API_KEY`, `OPENROUTER_BASE_URL`, zero external Hero cloud dependencies)
- [x] Linux + macOS bootstrap installer (`scripts/install.sh`) and launcher (`scripts/run.sh`) verified
- [x] Zero-terminal desktop launcher (`scripts/hero-blood-launch`) and one-file `.deb` / `.tar.gz` packaging (`Makefile`) built and verified
- [x] License and NOTICE verified across all bundle repos (`Apache-2.0`, Incubaid NV)
- [x] End-to-end local verification passed (`make test-e2e`: `.deb` + `.tar.gz` inspection, extracted tarball `hnav` `--debug` `ui_check` 0 faults, `scripts/test_e2e.sh` green)
- [ ] Explicit approval from Kristof before creating or pushing to any public GitHub repository
- [ ] Fresh-machine verification on clean Linux and macOS environments with only an OpenRouter key
- [ ] Blood community announcement draft review
