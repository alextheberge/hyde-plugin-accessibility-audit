# Accessibility Audit Plugin

Automate accessibility checks for your Hyde project. The plugin scans generated HTML for common WCAG issues such as missing image alt text, empty buttons, unusable placeholder links, and missing language or heading metadata.

## Features

- 🔎 **HTML Scanning** – Inspect `_site/` (or any directory) for accessibility concerns.
- 🖼️ **Image Alt Detection** – Flag images with missing or empty `alt` attributes.
- 🔗 **Interactive Control Checks** – Catch empty buttons and placeholder links that lack accessible labels.
- 🏷️ **Document Structure** – Warn when pages are missing `<h1>` headings or `lang` attributes.
- 📄 **JSON Reports** – Export machine-readable summaries to integrate with CI pipelines.

## Commands

```bash
# Scan the default _site directory
hyde plugins exec accessibility-audit:scan

# Scan a custom directory
hyde plugins exec accessibility-audit:scan --dir=public

# Save a JSON report
hyde plugins exec accessibility-audit:scan --report=reports/a11y.json
```

## Output

The command prints a summary table to the Hyde console. When `--report` is provided, a JSON document is written containing the detected issues, totals, and timestamp.

## Requirements

No external tooling is required. The plugin performs static analysis of HTML output and runs entirely inside Hyde.

## License

MIT © Hyde Engineering
