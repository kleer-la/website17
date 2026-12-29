require 'spec_helper'
require './app'
require 'json'
require 'nokogiri'

# A concepts resource is a glossary: a map of stages and one card per concept,
# each card at its own URL so it can be found and linked on its own.
describe 'a resource of the concepts format' do
  include Rack::Test::Methods

  def app
    Sinatra::Application.new
  end

  let(:doc) { JSON.parse(File.read('./spec/fixtures/resource_concepts.json')) }

  before do
    allow(Resource).to receive(:create_one_keventer).with('conceptos-de-ia', 'es')
                                                    .and_return(Resource.new(doc, 'es'))
    allow(Resource).to receive(:create_one_keventer).with('conceptos-de-ia', 'en')
                                                    .and_return(Resource.new(doc, 'en'))
  end

  def html
    Nokogiri::HTML(last_response.body)
  end

  def json_ld_of_type(type)
    html.css('script[type="application/ld+json"]').map { |s| JSON.parse(s.text) }.find { |d| d['@type'] == type }
  end

  describe 'the resource page' do
    before { get '/es/recursos/conceptos-de-ia' }

    it 'shows the map: every concept a real link to its page, grouped by stage' do
      expect(last_response.status).to eq(200)
      stages = html.css('.concepts-map .concepts-stage')
      # A group reads as Keventer names it: the site adds no "Etapa N" and no
      # number, so a deck of themes is not read as a sequence. A deck that is
      # one writes the numbering in the name.
      expect(stages.map { |s| s.at_css('h2').text.strip })
        .to eq(['Cómo se fabrica', 'Qué pasa cuando le escribís', 'Cómo se pone a trabajar'])
      links = html.css('.concepts-map a.concepts-item').map { |a| a['href'] }
      expect(links).to eq(%w[/es/recursos/conceptos-de-ia/datos /es/recursos/conceptos-de-ia/modelo
                             /es/recursos/conceptos-de-ia/token /es/recursos/conceptos-de-ia/agente])
    end

    it 'shows the trail to it and describes it as a breadcrumb list' do
      trail = html.at_css('.concepts-head nav.concepts-trail')
      expect(trail.css('a').map { |a| [a.text.strip, a['href']] }).to eq([%w[Recursos /es/recursos]])
      expect(trail.at_css('[aria-current="page"]').text.strip).to eq('Conceptos de IA sin jerga')
      crumbs = json_ld_of_type('BreadcrumbList')['itemListElement']
      expect(crumbs.map { |c| [c['name'], c['item']] }).to eq(
        [['Kleer', 'https://www.kleer.la/es/'], ['Recursos', 'https://www.kleer.la/es/recursos'],
         ['Conceptos de IA sin jerga', nil]]
      )
    end

    it 'welcomes the reader with a way to the first card' do
      welcome = html.at_css('.concepts-welcome')
      expect(welcome.text).to include('Elige una pregunta del mapa')
      expect(welcome.at_css('a').text.strip).to eq('Ir a la primera carta')
      expect(welcome.at_css('a')['href']).to eq('/es/recursos/conceptos-de-ia/datos')
    end

    # The welcome is the same for every deck, so it says how to move around the
    # map, not what each card holds (an image to remember it by is in every card
    # of one deck and in few of another) nor that the groups are a sequence
    # (some decks are themes). What a deck holds goes in its intro.
    it 'says how to move around the map, without promising what each card holds or an order' do
      welcome = html.at_css('.concepts-welcome').text
      expect(welcome).to include('cartas relacionadas', 'una por una')
      expect(welcome).not_to include('una imagen para recordarlo', 'etapa', 'principio')
      # One word for the card, the one the decks use: not "ficha" here and "carta" there.
      expect(welcome).not_to include('ficha')
    end

    it 'tells a phone reader to tap a question' do
      expect(html.at_css('.concepts-howto').text).to include('Toca la pregunta')
    end

    it 'keeps the long description as an optional intro' do
      expect(html.at_css('.concepts-intro').inner_html).to include('<strong>opcional</strong>')
    end

    it 'puts the download form after the concepts' do
      body = last_response.body
      expect(body.index('id="download-form"')).to be > body.index('concepts-map')
    end

    it 'describes itself as a set of defined terms' do
      set = json_ld_of_type('DefinedTermSet')
      expect(set['name']).to eq('Conceptos de IA sin jerga')
      expect(set['url']).to eq('https://www.kleer.la/es/recursos/conceptos-de-ia')
      expect(set['hasDefinedTerm'].map { |t| t['url'] })
        .to include('https://www.kleer.la/es/recursos/conceptos-de-ia/token')
      expect(set['hasDefinedTerm'].first).to include('@type' => 'DefinedTerm', 'name' => 'Datos de entrenamiento')
    end
  end

  describe 'a concept page' do
    before { get '/es/recursos/conceptos-de-ia/token' }

    it 'shows the card: stage, name, question and every part' do
      expect(last_response.status).to eq(200)
      card = html.at_css('.concepts-card')
      expect(card.at_css('.concepts-eyebrow').text.strip).to eq('Qué pasa cuando le escribís')
      expect(card.at_css('h1').text).to eq('Token')
      expect(card.at_css('.concepts-question').text).to eq('¿Qué es un token?')
      expect(card.at_css('.concepts-definition').text).to include('La unidad en que el modelo lee y escribe.')
      expect(card.at_css('.concepts-media .toks span')).not_to be_nil
      expect(card.text).to include('Una imagen para recordarlo', 'Analogía de Token.')
      expect(card.at_css('.concepts-wrong').text).to eq('Malentendido de Token.')
      expect(card.text).to include('Corrección de Token.', 'Qué cambia en la práctica', 'Práctica de Token.')
    end

    it 'links the related concepts that exist, and leaves the missing ones out' do
      related = html.css('.concepts-related a').map { |a| a['href'] }
      expect(related).to eq(['/es/recursos/conceptos-de-ia/modelo'])
    end

    it 'links the previous and next concepts' do
      expect(html.at_css('.concepts-nav a.prev')['href']).to eq('/es/recursos/conceptos-de-ia/modelo')
      expect(html.at_css('.concepts-nav a.next')['href']).to eq('/es/recursos/conceptos-de-ia/agente')
    end

    # The way back is the trail to the card: the deck's link goes to the map
    # (on a phone the only way back while reading, so the bar stays at the
    # top), and the position says where in the deck the card is.
    it 'gives the reader the trail back to the map and where they are' do
      bar = html.at_css('.concepts-topbar')
      trail = bar.css('nav.concepts-trail a').map { |a| [a.text.strip, a['href']] }
      expect(trail).to eq([%w[Recursos /es/recursos],
                           ['Conceptos de IA sin jerga', '/es/recursos/conceptos-de-ia']])
      expect(bar.text).to include('3 de 4')
      expect(bar.text).not_to include('Volver al mapa')
    end

    # The same trail as structured data, so search results show it instead
    # of the URL; the card closes it, as the page it is.
    it 'describes the trail as a breadcrumb list, the card last' do
      crumbs = json_ld_of_type('BreadcrumbList')['itemListElement']
      expect(crumbs.map { |c| [c['position'], c['name'], c['item']] }).to eq(
        [[1, 'Kleer', 'https://www.kleer.la/es/'], [2, 'Recursos', 'https://www.kleer.la/es/recursos'],
         [3, 'Conceptos de IA sin jerga', 'https://www.kleer.la/es/recursos/conceptos-de-ia'], [4, 'Token', nil]]
      )
    end

    # The map is the way around, not part of the card: its stages are not
    # headings, so the card's outline starts at its own h1.
    it 'leaves the stages of the map out of its outline' do
      expect(html.css('.concepts-mappane h1, .concepts-mappane h2, .concepts-mappane h3')).to be_empty
      expect(html.css('.concepts-map .concepts-stage-title').map { _1.text.strip })
        .to eq(['Cómo se fabrica', 'Qué pasa cuando le escribís', 'Cómo se pone a trabajar'])
    end

    it 'marks the concept as the one open in the map' do
      expect(html.at_css('.concepts-map a.concepts-item.on')['href']).to eq('/es/recursos/conceptos-de-ia/token')
    end

    # The name is what people search for; the question ran past what results
    # show and left the name out.
    it 'is its own page for search engines' do
      expect(html.at_css('title').text).to include('Token: qué es y cómo usarlo')
      expect(html.at_css('meta[name="description"]')['content']).to eq('La unidad en que el modelo lee y escribe.')
      expect(html.at_css('link[rel="canonical"]')['href'])
        .to eq('https://www.kleer.la/es/recursos/conceptos-de-ia/token')
    end

    # Each resource is its own kind of deck: what fits a glossary ("qué es y
    # cómo usarlo") may not fit another, so a card can say its own.
    context 'with its own SEO title and description' do
      let(:doc) do
        data = JSON.parse(File.read('./spec/fixtures/resource_concepts.json'))
        token = data['concepts'].find { |c| c['slug'] == 'token' }
        token['seo_title'] = 'Qué es un token en IA'
        token['seo_description'] = 'Por qué los modelos cuentan en tokens y no en palabras.'
        data
      end

      it 'uses them instead of the ones built from the name and the definition' do
        expect(html.at_css('title').text).to include('Qué es un token en IA')
        expect(html.at_css('title').text).not_to include('qué es y cómo usarlo')
        expect(html.at_css('meta[property="og:title"]')['content']).to eq('Qué es un token en IA')
        expect(html.at_css('meta[name="description"]')['content'])
          .to eq('Por qué los modelos cuentan en tokens y no en palabras.')
      end

      it 'keeps the definition for its defined term' do
        expect(json_ld_of_type('DefinedTerm')['description']).to eq('La unidad en que el modelo lee y escribe.')
      end
    end

    context 'with quotes in its name' do
      let(:doc) do
        data = JSON.parse(File.read('./spec/fixtures/resource_concepts.json'))
        data['concepts'].find { |c| c['slug'] == 'modelo' }['name'] = 'El "modelo"'
        data
      end

      it 'escapes them in its title' do
        get '/es/recursos/conceptos-de-ia/modelo'

        expect(html.at_css('meta[property="og:title"]')['content'])
          .to eq('El "modelo": qué es y cómo usarlo')
      end
    end

    # Search results show about 160 characters; a description cut mid-word
    # ("las soluciones camb...") read as broken.
    context 'with a definition longer than a search result shows' do
      let(:first_sentence) do
        'Marco para entender el progreso que una persona quiere lograr en una situación concreta.'
      end
      let(:definition) do
        "#{first_sentence} Un job no es una tarea: las tareas y las soluciones cambian, el job permanece en el tiempo."
      end
      let(:doc) do
        data = JSON.parse(File.read('./spec/fixtures/resource_concepts.json'))
        data['concepts'].find { |c| c['slug'] == 'token' }['definition'] = definition
        data
      end

      it 'ends its description at the last whole sentence that fits' do
        expect(html.at_css('meta[name="description"]')['content']).to eq(first_sentence)
      end

      it 'keeps the whole definition for its defined term' do
        expect(json_ld_of_type('DefinedTerm')['description']).to eq(definition)
      end

      context 'when its first sentence alone does not fit' do
        let(:definition) { "Una sola oración que sigue #{'y sigue ' * 25}hasta terminar." }

        it 'ends its description at the last whole word' do
          description = html.at_css('meta[name="description"]')['content']
          cut = description.delete_suffix('…')
          expect(description.length).to be <= 160
          expect(description).to end_with('…')
          expect(definition).to start_with(cut)
          expect(definition[cut.length]).to eq(' ')
        end
      end
    end

    it 'describes itself as a defined term of the set' do
      term = json_ld_of_type('DefinedTerm')
      expect(term).to include('name' => 'Token', 'description' => 'La unidad en que el modelo lee y escribe.',
                              'url' => 'https://www.kleer.la/es/recursos/conceptos-de-ia/token')
      expect(term['inDefinedTermSet']).to include('@type' => 'DefinedTermSet',
                                                  'url' => 'https://www.kleer.la/es/recursos/conceptos-de-ia')
      # schema.org's validator warns on inLanguage: DefinedTerm is not a CreativeWork
      expect(term).not_to have_key('inLanguage')
    end

    # The card's text links to other cards where it is marked (#433).
    context 'with links marked in its text' do
      let(:doc) do
        data = JSON.parse(File.read('./spec/fixtures/resource_concepts.json'))
        token = data['concepts'].find { |c| c['slug'] == 'token' }
        token['definition'] = 'Lo que lee un [[modelo|modelo]] <i>de verdad</i>.'
        token['practice'] = 'Cuenta en [[datos]] y en [[nada|nada]].'
        data
      end

      it 'links the marks to their cards and escapes the rest' do
        card = html.at_css('.concepts-card')
        expect(card.at_css('.concepts-definition a.concepts-link')['href']).to eq('/es/recursos/conceptos-de-ia/modelo')
        expect(card.at_css('.concepts-definition').inner_html).to include('&lt;i&gt;de verdad&lt;/i&gt;')
        expect(card.css('.concepts-block a.concepts-link').map(&:text)).to eq(['Datos de entrenamiento'])
        expect(card.text).not_to include('[[')
      end

      it 'describes itself without the marks' do
        expect(html.at_css('meta[name="description"]')['content']).to eq('Lo que lee un modelo <i>de verdad</i>.')
        expect(json_ld_of_type('DefinedTerm')['description']).to eq('Lo que lee un modelo <i>de verdad</i>.')
      end
    end

    # The alternate was given with its language prefix, and the metatags add
    # it again: /es/es/recursos/..., a 404 (#436).
    it 'declares its own URL as its language and x-default, with one language prefix' do
      own = 'https://www.kleer.la/es/recursos/conceptos-de-ia/token'

      expect(html.at_css('link[rel="alternate"][hreflang="es"]')['href']).to eq(own)
      expect(html.at_css('link[rel="alternate"][hreflang="x-default"]')['href']).to eq(own)
      expect(last_response.body).not_to include('/es/es/')
    end

    # A card exists in one language: no other locale to offer (#441).
    it 'offers no alternate locale' do
      expect(html.at_css('meta[property="og:locale:alternate"]')).to be_nil
    end

    it 'does not offer the download form in the card page hero' do
      expect(html.at_css('#resource-detail-hero')).to be_nil
    end
  end

  # A card paired in Keventer with its translation links to it: both pages are
  # the same card for Google, and the language switch lands on the card, not on
  # the map of the other language (#480).
  describe 'a concept page with its translation' do
    let(:doc) do
      data = JSON.parse(File.read('./spec/fixtures/resource_concepts.json'))
      data.merge!('title_en' => 'AI concepts', 'slug_en' => 'ai-concepts')
      data['concepts'].find { |c| c['slug'] == 'token' }['translation_slug'] = 'token-en'
      data
    end

    before { get '/es/recursos/conceptos-de-ia/token' }

    it 'declares both languages, each at its own card, and Spanish as x-default' do
      own = 'https://www.kleer.la/es/recursos/conceptos-de-ia/token'

      expect(html.at_css('link[rel="alternate"][hreflang="es"]')['href']).to eq(own)
      expect(html.at_css('link[rel="alternate"][hreflang="en"]')['href'])
        .to eq('https://www.kleer.la/en/resources/ai-concepts/token-en')
      expect(html.at_css('link[rel="alternate"][hreflang="x-default"]')['href']).to eq(own)
    end

    it 'switches language to the translated card' do
      expect(html.at_css('a.language-switcher')['href']).to end_with('/en/resources/ai-concepts/token-en')
    end

    it 'keeps to its own language a card with no translation' do
      get '/es/recursos/conceptos-de-ia/datos'

      expect(html.at_css('link[rel="alternate"][hreflang="en"]')).to be_nil
      expect(html.at_css('a.language-switcher')['href']).to end_with('/en/resources/ai-concepts')
    end
  end

  it 'answers 404 for a concept the resource does not have' do
    get '/es/recursos/conceptos-de-ia/nada'

    expect(last_response.status).to eq(404)
  end

  it 'answers 404 for a concept of a resource of another format' do
    allow(Resource).to receive(:create_one_keventer).with('conceptos-de-ia', 'es')
                                                    .and_return(Resource.new(doc.merge('format' => 'card'), 'es'))

    get '/es/recursos/conceptos-de-ia/token'

    expect(last_response.status).to eq(404)
  end

  it 'answers 404 when the resource has no concepts in that language' do
    get '/en/resources/conceptos-de-ia/token'

    expect(last_response.status).to eq(404)
  end

  it 'follows the resource to its current slug' do
    allow(Resource).to receive(:create_one_keventer).with('viejo', 'es').and_return(Resource.new(doc, 'es'))

    get '/es/recursos/viejo/token'

    expect(last_response.status).to eq(301)
    expect(last_response.location).to end_with('/es/recursos/conceptos-de-ia/token')
  end

  # Credits at the foot of each card: the authors, Kleer and the license
  # (kleer-la/eventer#248).
  describe 'the credits of a card' do
    let(:doc) do
      JSON.parse(File.read('./spec/fixtures/resource_concepts.json'))
          .merge('authors' => [{ 'name' => 'Ana Pérez' }, { 'name' => 'Luis Gómez' }],
                 'license' => 'CC-BY-SA-4.0', 'license_url' => 'https://creativecommons.org/licenses/by-sa/4.0/')
    end

    it 'names the authors and Kleer, and links the license in the language of the page' do
      get '/es/recursos/conceptos-de-ia/token'

      credits = html.at_css('.concepts-card .concepts-credits')
      expect(credits.text).to include('Ana Pérez y Luis Gómez', 'Kleer', 'CC BY-SA 4.0')
      license = credits.at_css('a[rel="license"]')
      expect(license['href']).to eq('https://creativecommons.org/licenses/by-sa/4.0/deed.es')
      expect(license.text).to eq('CC BY-SA 4.0')
    end

    # The card already names them, so its page leaves out the authors section
    # below it; the map, which has no credits line, keeps it (kleer-marketing#179).
    it 'is the only place a card page names the authors' do
      get '/es/recursos/conceptos-de-ia/token'
      expect(html.css('.landing-blog-authors__container')).to be_empty

      get '/es/recursos/conceptos-de-ia'
      expect(html.css('.landing-blog-authors__container .trainer-card__name').map { |n| n.text.strip })
        .to eq(['Ana Pérez', 'Luis Gómez'])
    end

    context 'without authors or license' do
      let(:doc) { JSON.parse(File.read('./spec/fixtures/resource_concepts.json')) }

      it 'leaves the credits out' do
        get '/es/recursos/conceptos-de-ia/token'

        expect(last_response.status).to eq(200)
        expect(html.at_css('.concepts-credits')).to be_nil
      end
    end
  end

  # Content users load the media now; Keventer refuses what runs code, and the
  # site takes it out again in case something got through (kleer-la/eventer#245).
  describe 'the media of a card' do
    let(:doc) do
      data = JSON.parse(File.read('./spec/fixtures/resource_concepts.json'))
      token = data['concepts'].find { |c| c['slug'] == 'token' && c['lang'] == 'es' }
      token['media'] = '<style>.x{color:red}</style><div class="x" style="display:flex">ok</div>' \
                       '<svg viewBox="0 0 2 2"><circle r="1"/></svg>' \
                       '<img src="/a.png" onerror="alert(1)"><script>alert(2)</script><a href="javascript:x()">j</a>'
      data
    end

    it 'shows HTML, SVG and CSS, without what runs code' do
      get '/es/recursos/conceptos-de-ia/token'

      media = html.at_css('.concepts-media')
      expect(media.at_css('div.x[style]').text).to eq('ok')
      expect(media.at_css('style').text).to include('.x{color:red}')
      expect(media.at_css('svg circle')).not_to be_nil
      expect(media.at_css('script')).to be_nil
      expect(media.at_css('img')['onerror']).to be_nil
      expect(media.at_css('a')['href']).to be_nil
    end
  end
end
