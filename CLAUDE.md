# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

This is a Ruby Sinatra web application for Kleer's corporate website. It's a bilingual (Spanish/English) website that handles course catalogs, blog content, resources, and client information. The application integrates with external APIs for event management and supports various content types including training courses, blog articles, and downloadable resources.

### L'Atelier Integration

The application also serves **L'Atelier**, a Google Meet add-on for remote collaboration, when accessed via `latelier.*` subdomains:

- **Product**: L'Atelier is a lightweight Google Meet add-on that transforms video meetings into virtual studios for small businesses
- **Features**: Instant video meetings, virtual desks for availability signaling, virtual rooms for group collaboration
- **Target**: Small businesses using Google Workspace who need spontaneous collaboration tools
- **Access**: Served as a single-page application (SPA) at `latelier.kleer.la` and `latelier.localhost:4567` during development
- **Legal**: Includes comprehensive Privacy Policy and Terms of Service accessible via hash routing (`#privacy`, `#terms`)
- **Contact**: `latelier@kleer.la` for general inquiries, `latelier+privacy@kleer.la` for privacy concerns, `latelier+legal@kleer.la` for legal matters

## Technology Stack

- **Framework**: Sinatra (Ruby web framework)
- **Ruby Version**: 4.0.10
- **Template Engine**: ERB
- **Testing**: RSpec for unit tests, Cucumber for integration/system tests
- **Deployment**: Kamal to Hetzner Ubuntu server
- **External APIs**: Keventer API for event management
- **Caching**: Custom CacheService using concurrent-ruby
- **Internationalization**: R18n with Spanish and English support

## Development Environment Context

**Important**: Claude Code runs on the host, which has no Ruby. Every `bundle`, `rspec`, `cucumber`, `rubocop` and `bin/deploy` command goes through this repo's own devcontainer (`devcontainer-website17-1`), which mounts the repo at `/app`. File operations and git happen on the host as usual. If the container is stopped: `docker start devcontainer-website17-1`. Do not use eventer's container (`eventer_devcontainer-app-1`): it is a different app.

## Common Commands

### Development
```bash
# Start development server with auto-reload
gem install rerun
rerun 'ruby app.rb -o 0'

# Or with Puma
puma -p 4567

# Start with Docker
docker compose run --service-ports website17 bash
bundle install
puma -p 4567
```

### Testing
```bash
docker exec devcontainer-website17-1 bash -lc 'cd /app && bundle exec rspec'
docker exec devcontainer-website17-1 bash -lc 'cd /app && bundle exec rspec spec/metatags_spec.rb'
docker exec devcontainer-website17-1 bash -lc 'cd /app && bundle exec cucumber'
docker exec devcontainer-website17-1 bash -lc 'cd /app && bundle exec cucumber features/page_titles.feature'
```

Performance (`spec/performance`, tagged `perf`, left out of the normal run): Lighthouse, in mobile mode, on a deployed site. The QA deploy runs it on its own (see Deployment). Rules on what each page requests while it loads fail the spec; examples are no reCAPTCHA before a form opens, one site stylesheet, a JavaScript cap and an image cap. Timings (score, FCP, LCP, TBT) are the median of `PERF_RUNS` runs (3 by default) and only get reported, because a single run varies by seconds. The HTML reports stay in `tmp/perf/`. Lighthouse, Node and Chromium are part of the devcontainer image, with Lighthouse pinned in `tools/lighthouse`; changing that version means rebuilding the container.
```bash
docker exec devcontainer-website17-1 bash -lc 'cd /app && bundle exec rake "perf[https://qa.kleer.la,https://www.kleer.la]"'
```

### Deployment
`bin/deploy` runs on the **host**, not in the devcontainer (which mounts only the repo: no Docker socket, no `~/.ssh`). It runs Kamal in its official image (the version in `Gemfile.lock`) as the host user, with the repo, the Docker socket and `~/.ssh` mounted. Secrets live in the `env:` section of the encrypted `config/credentials.yml.enc`; `.kamal/secrets-common` reads them with `bin/secret NAME`, which needs `config/master.key` (not in git; `bin/secret --edit` changes them: see its header for running it from the host, since the devcontainer has no editor). Kamal builds from a git clone at HEAD: **commit first**, because uncommitted changes never ship and an unchanged SHA silently reuses the previous image.
```bash
bin/deploy deploy -d qa       # QA (qa.kleer.la); check it before production
bin/deploy deploy             # production (www.kleer.la)
bin/deploy app version -d qa  # which commit is running (drop -d qa for production)
```

Kamal hooks (`.kamal/hooks`, tested in `spec/kamal_hooks_spec.rb`) tie the two deploys to the performance specs. After a QA deploy, `post-deploy` runs `rake perf` with one run per page against QA, with production as the baseline. That adds ~3 minutes, and the log stays in `tmp/perf/qa-<sha>.log`. If the specs pass, it records the commit in `tmp/perf/passed/` and as a `perf/qa` success status on the commit in GitHub (`bin/perf-status`); if they fail, it sets that status to failure. Before a production deploy, `pre-deploy` refuses any commit that isn't recorded locally or doesn't have a `perf/qa` success on GitHub, so production only gets exactly what passed in QA, whichever machine deployed it there. The specs run in the devcontainer (`docker exec`, from `bin/deploy`'s `PERF_COMMAND`), so it must be running. GitHub needs `GITHUB_TOKEN` in the credentials (a token that can read and write commit statuses on this repo); without it, or if GitHub can't be reached, only the local record counts. In an emergency, `SKIP_PERF=1 bin/deploy deploy` skips the check.

### Styles
Plain CSS, no build step (website17#464). The site-wide files live in `public/app/css/site/`; the app serves them joined as one stylesheet, `/app/css/site.css`, in the order of `SiteStylesheet::FILES` (`lib/site_stylesheet.rb`), so the browser makes one request. Later files win, so a new file goes where its rules should take precedence. The palette is custom properties in `site/tokens.css` (`var(--primary-blue)`). Page-specific files (`services-v2.css`, `podcasts.css`…) are linked from their views. Images in `url()` go from the site root (`/app/img/…`), not relative to the stylesheet. Edit the CSS and reload; there is nothing to compile.

### Utilities
```bash
# List all defined routes
rake routes

# I18n management
i18n-tasks missing    # Find missing translations
i18n-tasks unused     # Find unused translations
i18n-tasks find meta_tag.press  # Find specific translation usage
```

### Linting
```bash
# Run RuboCop for code style checking
rubocop
```

## Architecture Overview

### Application Structure
- **app.rb**: Main application file with Sinatra configuration, routes, and middleware
- **controllers/**: Route handlers organized by feature (blog, training, services, etc.)
- **lib/**: Business logic and models
  - **models/**: Data models for various entities (catalog, news, resources, etc.)
  - **services/**: Service layer for API integration and caching
  - **helpers/**: View helpers and utility functions
- **views/**: ERB templates organized by feature
- **spec/**: RSpec tests mirroring the lib structure
- **features/**: Cucumber integration tests

### Key Components

#### Controllers
- Controllers are organized by feature area (blog, training, services, clients, etc.)
- Each controller handles specific routes and delegates to appropriate models/services
- Common functionality is shared through `controllers/helper.rb`

#### Models
- Simple Ruby classes representing business entities
- Most models interact with external APIs rather than a local database
- Key models: Catalog, News, Resources, Recommended, Assessment

#### Services
- **ApiAccessible**: Mixin for API integration with caching support
- **CacheService**: Thread-safe caching with TTL support using concurrent-ruby
- **KeventerApi**: Integration with external event management system
- **FileStoreService**: File storage management

#### Internationalization
- Uses R18n for bilingual support (Spanish/English)
- Locale files in `locales/` directory
- Language detection and routing handled in `app.rb`

### External Integrations
- **Keventer API**: Event and course management system
- **AWS S3**: File storage for certificates and resources
- **Recaptcha**: Form protection
- **Coveralls**: Test coverage reporting

## Development Notes

### Environment Variables
Essential environment variables for development:
- `RECAPTCHA_SITE_KEY` / `RECAPTCHA_SECRET_KEY`: For form protection
- `KEVENTER_URL`: External API endpoint (use test environment for development)
- `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY`: For S3 integration

### Testing Strategy
- **TDD (Test-Driven Development)** - Write tests first, then implement functionality
- **Unit tests (RSpec)** for models and services
- **Integration tests (Cucumber)** for user workflows and view testing
- **System tests** for end-to-end functionality
- **Test coverage** tracked via SimpleCov and Coveralls

### NullInfrastructure Pattern
- Uses `NullJsonAPI` and `@api_client` for dependency injection in tests
- API calls are mocked using the Null Object pattern to avoid external dependencies
- Models provide `null_json_api` class methods for test setup
- Example:
  ```ruby
  # In tests
  Page.api_client = NullJsonAPI.new(nil, mock_data.to_json)
  
  # In models
  def self.load_from_keventer(lang, slug)
    return create(@api_client) if @api_client  # Test path
    # ... normal implementation
  end
  ```

### Caching Strategy
- Custom CacheService provides thread-safe caching with TTL
- Default TTL is controlled by `CACHE_TTL` environment variable (defaults to 1800 seconds/30 minutes)
- Cache keys typically include content type and language
- API responses are cached to reduce external API calls
- Cache can be cleared during development using `CacheService.clear`

### Environment Variables for Caching
- `CACHE_TTL`: Sets the default cache TTL in seconds (default: 1800)
  - Production: 1800 (30 minutes)
  - QA/Staging: 300 (5 minutes) for faster content updates
  - Development: 60 (1 minute) for rapid development

### URL Structure
- Multilingual routing: `/es/` for Spanish, `/en/` for English
- Permanent redirects defined in `PERMANENT_REDIRECT` hash in `app.rb`
- Short URLs handled via `/s/:short_code` route

### Content Management
- Blog articles and resources are managed via external APIs
- Course catalog is dynamically loaded from Keventer API
- Static content is managed through ERB templates
- Images support WebP format with fallbacks
- TODO:  Phase 4: Refactor POST route with fallback ParticipantRegistration