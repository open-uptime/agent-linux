# Contributing to OpenUptime Linux Agent

Thanks for your interest in contributing to the OpenUptime Linux monitoring agent.

## Development Setup

1. Clone the repository:
   ```bash
   git clone https://github.com/openuptime/agent-linux.git
   cd agent-linux
   ```

2. Create a test configuration:
   ```bash
   cp openuptime.cfg.example openuptime.cfg
   ```

3. Set your test platform URL, server UUID, and API key in `openuptime.cfg`.

## Testing Changes

Run the agent manually in debug mode:
```bash
sudo DEBUG=1 bash openuptime_agent.sh
```

Check the debug output in `/etc/openuptime/debug.log`.

## Coding Standards

- This agent is written in Bash. Maintain compatibility with Bash 4.0+.
- Use `shellcheck` to lint your changes before submitting:
  ```bash
  shellcheck openuptime_agent.sh
  shellcheck openuptime_install.sh
  ```
- Use meaningful variable names in UPPER_SNAKE_CASE for configuration and lower_snake_case for locals.
- Add comments for non-obvious logic, especially around metric collection from `/proc` and `/sys`.
- Preserve the existing retry logic (3 retries, exponential backoff: 5s, 15s, 45s).
- All HTTP requests must include the `Authorization: Bearer` header.

## Pull Request Process

1. Fork the repository and create a feature branch from `main`.
2. Make your changes following the coding standards above.
3. Test on at least one Linux distribution (Ubuntu, Debian, or CentOS recommended).
4. Write a clear commit message using conventional prefixes: `feat`, `fix`, `docs`, `refactor`, `chore`.
5. Open a pull request targeting `main` with a description of what changed and why.

## Upstream Sync

This agent is forked from [HetrixTools Linux Agent](https://github.com/hetrixtools/agent). When syncing upstream changes:

- Upstream changes are merged into a staging branch first.
- Conflicts in branding or URL handling are resolved in favor of OpenUptime's modifications.
- Document the upstream commit range in the CHANGELOG.

## Reporting Issues

Open an issue with:
- A clear title and description
- Steps to reproduce (for bugs)
- Your Linux distribution and version
- Bash version (`bash --version`)
- Relevant log output

## License

By contributing, you agree that your contributions will be licensed under the project's MIT license.
