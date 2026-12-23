#!/usr/bin/env ruby
# frozen_string_literal: true

# Copies blog posts from the repositories listed in _data/linked_repos.yml
# into this site before Jekyll builds it.
#
# For each linked repo, every Markdown file in its blog folder becomes a
# post in _posts/, and every other file in that folder (images, etc.) is
# copied to assets/linked/<repo>/ with links in the posts rewritten to match.
# The generated files are build output and are ignored by git.
#
# Environment:
#   LINKED_REPOS_TOKEN  token with read access to the linked repos (needed
#                       for private ones)
#   SITE_BASEURL        the site's base path, if it is not served from "/"

require "date"
require "fileutils"
require "open3"
require "tmpdir"
require "yaml"

ROOT = File.expand_path("..", __dir__)
POSTS_DIR = File.join(ROOT, "_posts")
ASSETS_DIR = File.join(ROOT, "assets", "linked")
MARKER = "linked-"
TOKEN = ENV["LINKED_REPOS_TOKEN"].to_s.strip
BASEURL = ENV["SITE_BASEURL"].to_s.chomp("/")
# Where linked repos are cloned from; only overridden when testing.
SOURCE_BASE = ENV.fetch("LINKED_REPOS_BASE", "https://github.com").chomp("/")
MARKDOWN = %w[.md .markdown].freeze

def warn_ci(message)
  puts(ENV["GITHUB_ACTIONS"] ? "::warning::#{message}" : "warning: #{message}")
end

def git(*args, dir: nil)
  env = { "GIT_TERMINAL_PROMPT" => "0" }
  unless TOKEN.empty?
    # Hand the token to git through its environment so it never appears in
    # a command line or in the clone's saved configuration.
    env.merge!(
      "GIT_CONFIG_COUNT" => "1",
      "GIT_CONFIG_KEY_0" => "http.https://github.com/.extraheader",
      "GIT_CONFIG_VALUE_0" => "Authorization: Basic #{["x-access-token:#{TOKEN}"].pack("m0")}"
    )
  end
  out, err, status = Open3.capture3(env, "git", *args, chdir: dir || Dir.pwd)
  [out, err, status.success?]
end

def slugify(text)
  text.downcase.gsub(/[^a-z0-9]+/, "-").gsub(/\A-|-\z/, "")
end

def split_front_matter(text)
  if text =~ /\A---\s*\n(.*?\n)?---\s*\n/m
    data = YAML.safe_load(Regexp.last_match(1).to_s, permitted_classes: [Date, Time]) || {}
    [data, Regexp.last_match.post_match]
  else
    [{}, text]
  end
end

# Point relative links and images at the copied assets; leave web links,
# site-absolute paths, anchors and mailto links alone.
def rewrite_links(body, asset_base, folder_files)
  fix = lambda do |target|
    path, suffix = target.split(/(?=[?#])/, 2)
    clean = path.sub(%r{\A\./}, "")
    next target if path =~ %r{\A([a-z][a-z0-9+.-]*:|/|#)}i || !folder_files.include?(clean)

    "#{asset_base}/#{clean}#{suffix}"
  end
  body
    .gsub(/(!?\[[^\]]*\]\()([^)\s]+)/) { "#{Regexp.last_match(1)}#{fix.call(Regexp.last_match(2))}" }
    .gsub(/((?:src|href)=["'])([^"']+)/) { "#{Regexp.last_match(1)}#{fix.call(Regexp.last_match(2))}" }
end

def sync_repo(entry, workdir)
  repo = entry.fetch("repo")
  folder = entry.fetch("path", "blog").to_s.gsub(%r{\A/+|/+\z}, "")
  name = slugify(repo.split("/").last)
  clone = File.join(workdir, name)

  args = ["clone", "--quiet", "--filter=blob:none", "--no-checkout"]
  args += ["--branch", entry["branch"]] if entry["branch"]
  _, err, ok = git(*args, "#{SOURCE_BASE}/#{repo}.git", clone)
  unless ok
    if TOKEN.empty?
      warn_ci("Skipped #{repo}: it is private and the BLOG_SYNC_TOKEN secret is not set. Its posts are not on this build.")
      return 0
    end
    abort("Could not read #{repo} with the BLOG_SYNC_TOKEN secret (expired, or no access to this repo?):\n#{err}")
  end

  git("sparse-checkout", "set", "--no-cone", "/#{folder}/", dir: clone)
  _, err, ok = git("checkout", "--quiet", dir: clone)
  abort("Could not check out #{repo}:\n#{err}") unless ok

  source = File.join(clone, folder)
  unless Dir.exist?(source)
    warn_ci("#{repo} has no #{folder}/ folder yet, so it has no posts.")
    return 0
  end

  files = Dir.glob("**/*", base: source).select { |f| File.file?(File.join(source, f)) }
  posts = files.select { |f| MARKDOWN.include?(File.extname(f).downcase) && File.basename(f, ".*").downcase != "readme" }
  others = files - posts - files.select { |f| MARKDOWN.include?(File.extname(f).downcase) }

  others.each do |file|
    target = File.join(ASSETS_DIR, name, file)
    FileUtils.mkdir_p(File.dirname(target))
    FileUtils.cp(File.join(source, file), target)
  end

  count = 0
  posts.each do |file|
    data, body = split_front_matter(File.read(File.join(source, file), encoding: "UTF-8"))
    if data["published"] == false || data["draft"] == true
      puts "  draft, not published: #{file}"
      next
    end

    stem = File.basename(file, ".*")
    date = stem[/\A\d{4}-\d{2}-\d{2}/]
    stem = stem.sub(/\A\d{4}-\d{2}-\d{2}-?/, "")
    date ||= data["date"].to_s[/\A\d{4}-\d{2}-\d{2}/]
    if date.nil?
      # Fall back to the day the file was first committed.
      out, = git("log", "--diff-filter=A", "--follow", "--format=%cs", "--", File.join(folder, file), dir: clone)
      date = out.lines.last.to_s.strip
    end
    abort("#{repo}/#{folder}/#{file}: could not work out a date for this post") if date.empty?

    unless data["title"]
      heading = body[/^#\s+(.+?)\s*#*\s*$/, 1]
      data["title"] = heading || stem.tr("-_", " ").capitalize
      body = body.sub(/\A\s*#\s+.+\n/, "") if heading
    end
    data["layout"] ||= "post"
    data["source_repo"] = repo
    # Posts often contain code with braces; do not run it through Liquid.
    data["render_with_liquid"] = false

    body = rewrite_links(body, "#{BASEURL}/assets/linked/#{name}", others)
    target = File.join(POSTS_DIR, "#{date}-#{MARKER}#{name}-#{slugify(stem)}.md")
    data["slug"] ||= slugify(stem)
    File.write(target, "#{YAML.dump(data)}---\n\n#{body.lstrip}")
    puts "  post: #{file} -> #{File.basename(target)}"
    count += 1
  end
  count
end

# Start clean so posts deleted from a linked repo disappear from the site.
Dir.glob(File.join(POSTS_DIR, "*-#{MARKER}*")).each { |f| File.delete(f) }
FileUtils.rm_rf(ASSETS_DIR)

entries = YAML.safe_load_file(File.join(ROOT, "_data", "linked_repos.yml")) || []
total = 0
Dir.mktmpdir("linked-repos") do |workdir|
  entries.each do |entry|
    puts "Syncing #{entry["repo"]}"
    total += sync_repo(entry, workdir)
  end
end
puts "Synced #{total} post(s) from #{entries.size} linked repo(s)."
