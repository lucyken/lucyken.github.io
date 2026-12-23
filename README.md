## Project for my personal blog

[Check it out](https://lucyken.github.io)

Thanks for the excellent free layout from the [Halve](https://taylantatli.github.io/Halve/) project.

### Running locally

Requires Ruby (version in `.ruby-version`) and Bundler.

```bash
bundle install
```

```bash
bundle exec jekyll serve --livereload
```

The site is then available at <http://localhost:4000>.

### Deploying

Pushing to `master` builds the site with Jekyll 4 and deploys it to GitHub Pages
through the workflow in `.github/workflows/pages.yml`. For this to work, the
repository's **Settings → Pages → Build and deployment → Source** must be set
to **GitHub Actions**.

### Posts from other repositories

Posts can live next to the project they describe. Every repository listed in
`_data/linked_repos.yml` has its `blog/` folder published here:

- Each Markdown file in `blog/` becomes a post. Name it
  `YYYY-MM-DD-title.md`, or leave the date off and the day the file was first
  committed is used.
- Front matter is optional. Without it, the first `# Heading` is the title.
  `tags`, `categories`, `image` and `description` work as in local posts.
- Add `published: false` to keep a post off the site.
- Images and other files in `blog/` are copied across, so link to them with
  relative paths such as `![Chart](images/chart.png)`.
- Nothing outside `blog/` is ever copied, and `README.md` files are skipped.

Pushing a change to `blog/` in a linked repository rebuilds this site within
a few minutes.

#### One-time setup: access token

1. Create a fine-grained personal access token (GitHub **Settings →
   Developer settings → Personal access tokens → Fine-grained tokens**) with
   access to this repository and every linked repository, and these
   repository permissions: **Contents: Read-only** and **Actions: Read and
   write**.
2. Save it as an Actions secret named `BLOG_SYNC_TOKEN` in this repository
   and in every linked repository (**Settings → Secrets and variables →
   Actions**).

#### Linking another repository

1. Add it to `_data/linked_repos.yml`.
2. Give the token access to it and add the `BLOG_SYNC_TOKEN` secret there.
3. Add this file to it as `.github/workflows/notify-site.yml` (change `main`
   if its default branch has another name):

```yaml
name: Update blog site

on:
  push:
    branches: [main]
    paths: ["blog/**"]
  workflow_dispatch:

permissions: {}

jobs:
  notify:
    runs-on: ubuntu-latest
    steps:
      - name: Ask the site to rebuild
        run: |
          curl --fail-with-body --silent --show-error -X POST \
            -H "Authorization: Bearer $BLOG_SYNC_TOKEN" \
            -H "Accept: application/vnd.github+json" \
            https://api.github.com/repos/lucyken/lucyken.github.io/actions/workflows/pages.yml/dispatches \
            -d '{"ref":"master"}'
        env:
          BLOG_SYNC_TOKEN: ${{ secrets.BLOG_SYNC_TOKEN }}
```
