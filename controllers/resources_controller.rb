require './lib/models/resources'
require './lib/models/assessment'

get %r{/(resources|recursos)/?} do
  resources_index
end
get %r{/(resources|recursos)/preview/?} do
  resources_index(preview: true)
end

# A draft, for the team to read before publishing it; the public path is a 404
# until then (#456). Before the card route, which would take `preview` for a slug.
get %r{/(resources|recursos)/preview/([a-z0-9_-]+)} do |base_path, slug|
  resource_page(base_path, slug, preview: true)
end

# A card of a draft, so the team can read it before publishing (#476).
get %r{/(resources|recursos)/preview/([a-z0-9_-]+)/([a-z0-9_-]+)} do |base_path, slug, concept_slug|
  concept_page(base_path, slug, concept_slug, preview: true)
end

def resources_index(preview = false)
  page = Page.load_from_keventer(session[:locale], 'recursos')
  @meta_tags.set! title: page.seo_title || t('meta_tag.resources.title'),
                  description: page.seo_description || t('meta_tag.resources.description'),
                  canonical: page.canonical || t('meta_tag.resources.canonical')

  @meta_tags.set! image: page.cover unless page.cover.nil?
  @meta_tags.set! noindex: true, nofollow: true if preview

  @active_tab_publicamos = 'active'
  @preview_list = preview
  @resources = if preview
                 Resource.create_list_keventer(:resources_preview_url)
               else
                 Resource.create_list_keventer
               end

  render_page :'resources/index'
end

# A card of a concepts resource, at its own URL so it can be found and linked
# on its own. It exists in the language it was written in; the English cards
# needn't mirror the Spanish ones, so it declares that one language only.
get %r{/(resources|recursos)/([a-z0-9_-]+)/([a-z0-9_-]+)} do |base_path, slug, concept_slug|
  concept_page(base_path, slug, concept_slug)
end

def concept_page(base_path, slug, concept_slug, preview: false)
  @active_tab_publicamos = 'active'

  lang = session[:locale] || 'es'
  partial_url = lang == 'es' ? 'recursos' : 'resources'

  @resource = Resource.create_one_keventer(slug, lang)
  redirect(@resource.redirect_url, 301) if @resource.redirect_url && !preview
  raise ResourceNotFoundError.new(slug) unless @resource.published || preview

  @meta_tags.set! noindex: true, nofollow: true if preview
  base = preview ? "/#{lang}/#{partial_url}/preview" : "/#{lang}/#{partial_url}"
  redirect to("#{base}/#{@resource.slug}/#{concept_slug}"), 301 if slug != @resource.slug

  @concept = @resource.concept(concept_slug) if @resource.concepts?
  halt 404 if @concept.nil?

  @concepts_base = "#{base}/#{@resource.slug}"
  alternates = concept_alternates(base_path, slug, lang, @concept)

  @meta_tags.set! title: concept_title(@concept),
                  description: concept_description(@resource, @concept),
                  canonical: "#{t('meta_tag.resources.canonical')}/#{@resource.slug}/#{@concept.slug}",
                  image: @resource.cover,
                  hreflang: alternates.keys,
                  alternate_paths: alternates

  @breadcrumbs = concepts_breadcrumbs(lang, partial_url, @resource, @concept)
  @json_ld = [concept_json_ld(@resource, @concept), breadcrumb_json_ld(@breadcrumbs)]
  # Rendered as is, so whatever could run code is taken out (kleer-la/eventer#245).
  @concept_media = MediaHtmlPolicy.clean(@markdown_renderer.render(@concept.media)) unless @concept.media.empty?
  @resource.long_description = @markdown_renderer.render(@resource.long_description)
  @also_download = @resource.also_download(3)

  render_page :'resources/show/show'
rescue ResourceNotFoundError
  halt 404
end

# The languages a card can be read in: its own, and the other one when
# Keventer pairs it with its translation and the resource is translated (#480).
# The language switch goes to that card; without one, to the map of the other
# language. Paths go without the language: the metatags put it in front (#436).
def concept_alternates(base_path, slug, lang, concept)
  router = RouterHelper.instance
  alternate_slug = router.set_alternate_route_with_fallback(base_path, slug, lang, Resource)
  paths = { lang.to_sym => "/#{RouterHelper.translate_path(base_path, lang)}/#{@resource.slug}/#{concept.slug}" }
  return paths if alternate_slug.nil? || concept.translation_slug.empty?

  other_lang = lang == 'es' ? 'en' : 'es'
  other_path = "/#{RouterHelper.translate_path(base_path, other_lang)}/#{alternate_slug}/#{concept.translation_slug}"
  router.set_alternate_route(other_path)
  paths.merge(other_lang.to_sym => other_path)
end

# Kleer › Recursos › the deck › the card: one definition for the trail the
# page shows and for its BreadcrumbList, so the two cannot drift (as in the
# blog). The page it is closes the list, without a link. The links are the
# published pages, preview or not: a draft has no trail worth indexing.
def concepts_breadcrumbs(lang, partial_url, resource, concept = nil)
  index = "/#{lang}/#{partial_url}"
  deck = "#{index}/#{resource.slug}"
  crumbs = [{ name: 'Kleer', path: "/#{lang}/", url: "https://www.kleer.la/#{lang}/" },
            { name: t('resources.concepts.breadcrumb'), path: index, url: "https://www.kleer.la#{index}" }]
  return crumbs << { name: resource.title } unless concept

  crumbs << { name: resource.title, path: deck, url: "https://www.kleer.la#{deck}" } << { name: concept.name }
end

# A card's own SEO title, set in Keventer, comes first: each resource is its
# own kind of deck. Without it, the name, which is what people search for
# ("jobs to be done", "OKRs").
def concept_title(concept)
  concept.seo_title.empty? ? t('resources.concepts.seo_title', name: concept.name) : concept.seo_title
end

# A card's own SEO description comes first. Without it, the definition, whole
# when it fits. When it does not, it ends at the last sentence that fits, so
# search results do not cut a word in half; a first sentence that runs past
# the limit ends at the last whole word.
CONCEPT_DESCRIPTION_MAX = 160
CONCEPT_DESCRIPTION_MIN_SENTENCE = 60

def concept_description(resource, concept)
  return concept.seo_description unless concept.seo_description.empty?

  text = concept_plain_text(resource, concept.definition)
  return text if text.length <= CONCEPT_DESCRIPTION_MAX

  fits = text[0, CONCEPT_DESCRIPTION_MAX]
  sentence_end = fits.rindex(/[.!?](?=\s|\z)/)
  return fits[0..sentence_end] if sentence_end && sentence_end >= CONCEPT_DESCRIPTION_MIN_SENTENCE

  words = text[0, CONCEPT_DESCRIPTION_MAX - 1]
  "#{words[0, words.rindex(' ') || words.length].rstrip.sub(/[,;:]\z/, '')}…"
end

# get '/recursos/:slug' do |slug|
# The languages a resource can be read in. It exists in one unless its
# translation really is there: offering /en/resources/<Spanish slug> named a
# page that answers 302 to the index, and an alternate that does not answer
# back is a pair Google drops — the same shape courses got rid of by declaring
# the one language they have. Setting the switcher's route is the same
# question, so it is asked once.
def resource_alternates(base_path, slug, lang, resource)
  alternate_slug = RouterHelper.instance.set_alternate_route_with_fallback(base_path, slug, lang, Resource)
  paths = { lang.to_sym => "/#{RouterHelper.translate_path(base_path, lang)}/#{resource.slug}" }
  return paths unless alternate_slug

  other_lang = lang == 'es' ? 'en' : 'es'
  paths.merge(other_lang.to_sym => "/#{RouterHelper.translate_path(base_path, other_lang)}/#{alternate_slug}")
end

get %r{/(resources|recursos)/([a-z0-9_-]+)} do |base_path, slug|
  resource_page(base_path, slug)
end

def resource_page(base_path, slug, preview: false)
  @active_tab_publicamos = 'active'

  lang = session[:locale] || 'es'
  partial_url = lang == 'es' ? 'recursos' : 'resources'

  redirect to("/#{lang}/#{partial_url}/retromat-planes-retrospectivas"), 301 if slug == 'retromat'

  @resource = Resource.create_one_keventer(slug, lang)
  # A replacement is the one thing a retired page forwards to (eventer#236);
  # the preview is for reading the draft, so it stays put.
  redirect(@resource.redirect_url, 301) if @resource.redirect_url && !preview
  # Before the redirect to the current slug: a retired page must not forward.
  raise ResourceNotFoundError.new(slug) unless @resource.published || preview

  @meta_tags.set! noindex: true, nofollow: true if preview
  base = preview ? "/#{lang}/#{partial_url}/preview" : "/#{lang}/#{partial_url}"
  redirect to("#{base}/#{@resource.slug}"), 301 if slug != @resource.slug

  # Check if resource has content in the requested language
  if @resource.title.to_s.strip.empty?
    flash[:error] = t('resources.not_found')
    redirect to("/#{lang}/#{partial_url}")
  end
  @is_assessment = @resource.format == 'assessment'

  alternates = resource_alternates(base_path, slug, lang, @resource)

  @meta_tags.set! title: @resource.tabtitle,
                  description: @resource.seo_description,
                  canonical: "#{t('meta_tag.resources.canonical')}/#{@resource.slug}",
                  image: @resource.cover,
                  hreflang: alternates.keys,
                  alternate_paths: alternates

  @json_ld = resource_json_ld(@resource)
  @concepts_base = "#{base}/#{@resource.slug}"
  if @resource.concepts?
    @breadcrumbs = concepts_breadcrumbs(lang, partial_url, @resource)
    @json_ld = [@json_ld, breadcrumb_json_ld(@breadcrumbs)]
  end

  @resource.long_description = @markdown_renderer.render(@resource.long_description)

  @also_download = if @is_assessment
                     []
                   else
                     @resource.also_download(3)
                   end

  render_page :'resources/show/show'
rescue ResourceNotFoundError
  status 404
end
