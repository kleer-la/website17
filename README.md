Website (update 2024)
---
En conjunto con nuestros amigos de Innqube.com (Mauro Strione), Cambá (Pablo de los Santos)
y la gran Alina Ryba    :)

Website
=======

Build & Coveralls
---
![Build Status](https://github.com/kleer-la/website17/actions/workflows/ci.yml/badge.svg?branch=master)
[![Coverage Status](https://coveralls.io/repos/github/kleer-la/website17/badge.svg?branch=master)](https://coveralls.io/github/kleer-la/website17?branch=master)

Code climate
---
[![Code Climate](https://codeclimate.com/github/kleer-la/website17/badges/gpa.svg)](https://codeclimate.com/github/kleer-la/website17)
[![Test Coverage](https://codeclimate.com/github/kleer-la/website17/badges/coverage.svg)](https://codeclimate.com/github/kleer-la/website17/coverage)
[![Issue Count](https://codeclimate.com/github/kleer-la/website17/badges/issue_count.svg)](https://codeclimate.com/github/kleer-la/website17)

CSS
---

Los estilos son CSS plano, sin compilar: se editan en `public/app/css/` (los de todo el sitio en `css/site/`, que la app sirve unidos como `/app/css/site.css`, en el orden de `SiteStylesheet::FILES` en `lib/site_stylesheet.rb`) y se fuerza el refresco con Ctrl+Shift+R.

Docker
---

Para desarrollar con docker
```cli
docker compose run --service-ports website17 bash
bundle install
# ruby app.rb -o 0
puma -p 4567
```

Routes
```cli
rake routes
```

Reload
```cli
gem install rerun
rerun 'ruby app.rb -o 0'
```

Soporte de HTTP/2?
```cli
curl -sI https://www.kleer.la -o/dev/null -w '%{http_version}\n'
```

WebP
```cli
sudo apt install webp
cwebp public/app/img/slide01.jpg -o public/app/img/slide01.webp
```
https://web.dev/serve-images-webp/

MetaTags inspirado en https://github.com/kpumuk/meta-tags

Deploy Heroku sin pipeline
```cli
# una vez - ambiente test (qa2.kleer.la)
heroku git:remote -a kleer-test
git remote rename heroku heroku-test
# cada deploy a test
git push heroku-test develop:main
```

```cli
# una vez - ambiente prod (www.kleer.la)
heroku git:remote -a kleer
# cada deploy a prod
git push heroku master:main
```

== Imagenes
    sudo apt-get install imagemagick
    convert ubuntuhandbook.png -quality 90 ubuntuhandbook.jpg

    sudo apt-get install webp
    cwebp -q 80 input.png -o output.webp

    for f in *.png; do cwebp $f -o $(echo $f | sed s/png$/webp/); done


## reCAPTCHA

Las claves deben ser de tipo **reCAPTCHA v2 "No soy un robot" (checkbox)**. Los
formularios usan `grecaptcha.render` (widget v2); una clave v3 o Enterprise
produce el error "El tipo de clave no es válido / Invalid key type" en el form.

Dominios autorizados en la clave (consola de admin): www.kleer.la, kleer.la,
www.kleer.es, latelier.kleer.la (prod) y qa.kleer.la, qa.latelier.kleer.la (qa).

Las claves se entregan como secretos de Kamal (`RECAPTCHA_SITE_KEY` /
`RECAPTCHA_SECRET_KEY` en la sección `env:` de `config/credentials.yml.enc`,
que se edita con `bin/secret --edit` y necesita `config/master.key`). Rotar
la clave solo requiere cambiarla ahí y redeployar (`bin/deploy deploy` y
`bin/deploy deploy -d qa`); no cambia imagen ni código.

Rotación 2026-06-24: site key pública `6LdjHzItAAAAAOQy0lLsqMe13dEWWX75vQd6FHk2`
(el secret nunca se versiona).

Para el funcionamiento de los test relacionados a recaptcha
```cli
export RECAPTCHA_SITE_KEY="<site key>"
export RECAPTCHA_SECRET_KEY="<secret key>"
```

```cli
export RECAPTCHA_SITE_KEY=6Le7oRETAAAAAETt105rjswZ15EuVJiF7BxPROkY
export RECAPTCHA_SECRET_KEY=6Le7oRETAAAAAL5a8yOmEdmDi3b2pH7mq5iH1bYK
```

Para consultar certificados
```cli
export AWS_ACCESS_KEY_ID="..."
export AWS_SECRET_ACCESS_KEY:="..."
export AWS_REGION="us-east-1"
```


Para probar con ambiente de prueba de keventer
```cli
export KEVENTER_URL="https://qa.eventos.kleer.la"
```

Para probar con ambiente LOCAL de keventer
```cli
KEVENTER_URL="http://eventer_devcontainer-app-1:3000" ./runserver.sh
```

Manejar I18m
```cli
i18n-tasks missing
i18n-tasks unused
i18n-tasks find meta_tag.press
```

System test 
```cli
cucumber -p system
```

To see the API calls and verbose logging (for development/debugging)
```cli
  RACK_ENV=development ./runserver.sh
```

Note: `RACK_ENV=test` is used for clean test output (suppresses logs), while `RACK_ENV=development` shows verbose API logging.