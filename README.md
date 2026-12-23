## Project for my personal blog

[Check it out](https://lucyken.github.io/lucykbees.github.io/)

Thanks for the excellent free layout from the [Halve](https://taylantatli.github.io/Halve/) project.

### Running locally

Requires Ruby (version in `.ruby-version`) and Bundler.

```bash
bundle install
```

```bash
bundle exec jekyll serve --livereload
```

The site is then available at <http://localhost:4000/lucykbees.github.io/>.

### Deploying

Pushing to `master` builds the site with Jekyll 4 and deploys it to GitHub Pages
through the workflow in `.github/workflows/pages.yml`. For this to work, the
repository's **Settings → Pages → Build and deployment → Source** must be set
to **GitHub Actions**.
