-- Accessibility Audit Plugin for Hyde
-- Scans generated HTML for common WCAG issues

hyde.log("info", "Accessibility Audit plugin loaded")

local function result_ok(command, data, warnings)
  data = data or {}
  if command then data.command = command end
  local payload = { data = data }
  if warnings and #warnings > 0 then payload.warnings = warnings end
  return true, payload
end

local function result_err(command, message)
  local payload = { errors = { message } }
  if command then
    payload.data = { command = command }
  end
  return false, payload
end

local function trim(str)
  return (str:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function read_file(path)
  -- Validate FS API availability
  if not hyde.fs or type(hyde.fs.read) ~= "function" then
    hyde.log("error", "[accessibility-audit] File system read API unavailable")
    return nil
  end
  
  local ok, content = pcall(hyde.fs.read, path)
  if not ok then return nil end
  return content
end

local function line_number(content, index)
  local sub = content:sub(1, index)
  local _, count = sub:gsub("\n", "\n")
  return count + 1
end

local function find_images(content, file)
  local issues = {}
  for markup in content:gmatch("<img[^>]*>") do
    local alt = markup:match("alt%s*=%s*\"(.-)\"") or markup:match("alt%s*=%s*'(.-)'")
    if alt == nil or trim(alt) == "" then
      local idx = content:find(markup, 1, true) or 0
      table.insert(issues, {
        type = "image-alt",
        message = "Image tag missing meaningful alt text",
        file = file,
        line = line_number(content, idx)
      })
    end
  end
  return issues
end

local function extract_text(markup)
  local text = markup:gsub("<[^>]+>", "")
  return trim(text:gsub("%s+", " "))
end

local function find_buttons(content, file)
  local issues = {}
  for markup in content:gmatch("<button[^>]*>.-</button>") do
    local text = extract_text(markup)
    local aria = markup:match("aria%-label%s*=%s*\"(.-)\"") or markup:match("aria%-label%s*=%s*'(.-)'")
    if (text == "" or text == nil) and (aria == nil or trim(aria) == "") then
      local idx = content:find(markup, 1, true) or 0
      table.insert(issues, {
        type = "button-label",
        message = "Button missing accessible label",
        file = file,
        line = line_number(content, idx)
      })
    end
  end
  return issues
end

local function find_links(content, file)
  local issues = {}
  for markup in content:gmatch("<a%s+[^>]*>.-</a>") do
    local href = markup:match("href%s*=%s*\"(.-)\"") or markup:match("href%s*=%s*'(.-)'") or ""
    local aria = markup:match("aria%-label%s*=%s*\"(.-)\"") or markup:match("aria%-label%s*=%s*'(.-)'") or ""
    local text = extract_text(markup)

    local is_placeholder = href == "" or href == "#" or href:match("^javascript:")
    if is_placeholder and trim(text) == "" and trim(aria) == "" then
      local idx = content:find(markup, 1, true) or 0
      table.insert(issues, {
        type = "link-placeholder",
        message = "Interactive link without destination or label",
        file = file,
        line = line_number(content, idx)
      })
    end
  end
  return issues
end

local function check_structure(content, file)
  local issues = {}

  local html_tag = content:match("<html[^>]*>")
  if html_tag then
    local lang = html_tag:match("lang%s*=%s*\"(.-)\"") or html_tag:match("lang%s*=%s*'(.-)'")
    if lang == nil or trim(lang) == "" then
      table.insert(issues, {
        type = "document-lang",
        message = "<html> element missing lang attribute",
        file = file,
        line = 1
      })
    end
  end

  if not content:match("<h1[^>]*>") then
    table.insert(issues, {
      type = "heading-h1",
      message = "Document missing a top-level <h1> heading",
      file = file,
      line = 1
    })
  end

  return issues
end

local function analyze_file(path)
  local content = read_file(path)
  if not content then return {} end

  local issues = {}
  local sections = {
    find_images(content, path),
    find_buttons(content, path),
    find_links(content, path),
    check_structure(content, path)
  }

  for _, group in ipairs(sections) do
    for _, issue in ipairs(group) do
      table.insert(issues, issue)
    end
  end

  return issues
end

local function find_html_files(target)
  local pattern = target
  if hyde.fs.is_directory and hyde.fs.is_directory(target) or target:sub(-1) == "/" then
    pattern = target:gsub("/+$", "") .. "/**/*.html"
  elseif target:sub(-5) ~= ".html" then
    pattern = target .. "/**/*.html"
  end

  local files = hyde.fs.glob(pattern)
  local results = {}
  for _, file in ipairs(files) do
    if hyde.fs.exists(file) then
      table.insert(results, file)
    end
  end
  return results
end

local function summarize(issues)
  local counts = {}
  for _, issue in ipairs(issues) do
    counts[issue.type] = (counts[issue.type] or 0) + 1
  end
  return counts
end

-- Accepted arguments:
--   `dir` (string, optional): The directory of generated HTML files to scan.
--                           Defaults to "_site".
--   `report` (string, optional): If provided, a JSON report will be written to this file path.
hyde.commands.register("accessibility-audit:scan", {
  description = "Scan HTML for accessibility issues",
  run = function(args)
    -- Validate args is a table
    if type(args) ~= "table" then
      hyde.log("error", "[accessibility-audit] Invalid arguments: expected table")
      return result_err("accessibility-audit:scan", "Invalid arguments: expected table with optional 'dir' and 'report' fields")
    end

    -- Validate dir parameter
    local target_dir = args.dir or "_site"
    if type(target_dir) ~= "string" or #target_dir == 0 then
      hyde.log("error", "[accessibility-audit] Invalid 'dir' parameter")
      return result_err("accessibility-audit:scan", "Invalid 'dir' parameter: expected non-empty string (e.g., '_site')")
    end

    -- Validate report parameter if provided
    local report_path = args.report
    if report_path ~= nil then
      if type(report_path) ~= "string" or #report_path == 0 then
        hyde.log("error", "[accessibility-audit] Invalid 'report' parameter")
        return result_err("accessibility-audit:scan", "Invalid 'report' parameter: expected non-empty string path (e.g., 'accessibility-report.json')")
      end
    end

    if not hyde.fs or not hyde.fs.exists then
      hyde.log("error", "[accessibility-audit] File system API unavailable")
      return result_err("accessibility-audit:scan", "File system API unavailable")
    end

    if not hyde.fs.exists(target_dir) then
      local msg = string.format("Target path '%s' does not exist", target_dir)
      hyde.log("error", "[accessibility-audit] " .. msg)
      if hyde.ui and hyde.ui.console and hyde.ui.console.log then
        hyde.ui.console.log("⚠️ " .. msg)
      end
      return result_err("accessibility-audit:scan", msg)
    end

    local files = find_html_files(target_dir)
    if #files == 0 then
      local msg = string.format("No HTML files found under %s", target_dir)
      hyde.log("warning", "[accessibility-audit] " .. msg)
      if hyde.ui and hyde.ui.console and hyde.ui.console.log then
        hyde.ui.console.log("ℹ️ " .. msg)
      end
      return result_ok("accessibility-audit:scan", { files_scanned = 0, total_issues = 0 })
    end

    hyde.log("info", string.format("[accessibility-audit] Scanning %d HTML files", #files))
    if hyde.ui and hyde.ui.console and hyde.ui.console.log then
      hyde.ui.console.log(string.format("🔍 Scanning %d HTML files for accessibility issues...\n", #files))
    end

    local all_issues = {}
    for _, file in ipairs(files) do
      local issues = analyze_file(file)
      if #issues > 0 then
        if hyde.ui and hyde.ui.console and hyde.ui.console.log then
          hyde.ui.console.log(string.format("❌ %s", file))
          for _, issue in ipairs(issues) do
            hyde.ui.console.log(string.format("   • [%s] line %d: %s", issue.type, issue.line or 0, issue.message))
            table.insert(all_issues, issue)
          end
          hyde.ui.console.log("")
        else
          for _, issue in ipairs(issues) do
            table.insert(all_issues, issue)
          end
        end
      end
    end

    local total = #all_issues
    if total == 0 then
      hyde.log("info", string.format("[accessibility-audit] No issues detected in %d files", #files))
      if hyde.ui and hyde.ui.console and hyde.ui.console.log then
        hyde.ui.console.log(string.format("✅ Great! No accessibility issues detected in %d files.", #files))
      end
    else
      local counts = summarize(all_issues)
      hyde.log("warning", string.format("[accessibility-audit] Found %d issues across %d files", total, #files))
      if hyde.ui and hyde.ui.console and hyde.ui.console.log then
        hyde.ui.console.log("📊 Issue summary:")
        for issue_type, count in pairs(counts) do
          hyde.ui.console.log(string.format("   %s: %d", issue_type, count))
        end
        hyde.ui.console.log(string.format("\n❗ Total issues: %d across %d files", total, #files))
      end
    end

    if report_path then
      local payload = {
        generated_at = os.date("!%Y-%m-%dT%H:%M:%SZ"),
        target = target_dir,
        files_scanned = #files,
        total_issues = #all_issues,
        issues = all_issues
      }
      local ok, encoded = pcall(hyde.json.encode, payload)
      if ok then
        local write_ok, write_err = pcall(hyde.fs.write, report_path, encoded)
        if write_ok then
          hyde.log("info", "[accessibility-audit] Report written to " .. report_path)
          if hyde.ui and hyde.ui.console and hyde.ui.console.log then
            hyde.ui.console.log(string.format("📝 Report written to %s", report_path))
          end
        else
          hyde.log("error", "[accessibility-audit] Failed to write report: " .. (write_err or "unknown error"))
          if hyde.ui and hyde.ui.console and hyde.ui.console.log then
            hyde.ui.console.log("⚠️ Failed to write report file")
          end
        end
      else
        hyde.log("error", "[accessibility-audit] Failed to encode JSON report")
        if hyde.ui and hyde.ui.console and hyde.ui.console.log then
          hyde.ui.console.log("⚠️ Failed to encode JSON report; skipping write.")
        end
      end
    end

    return result_ok("accessibility-audit:scan", {
      files_scanned = #files,
      total_issues = total,
      issues = all_issues
    })
  end
})

hyde.log("info", "Accessibility Audit commands registered")
