OUT      := out
SRC      := src
STATIC   := static
STYLES   := $(SRC)/styles
JINJA    := jinja
SASS     := pysassc
PYTHON   ?= python3
TMP      := .build
FRONT    := awk 'NR==1&&/^---$$/{f=1;next} f&&/^---$$/{exit} f'
BODY     := awk 'NR==1&&/^---$$/{f=1;next} f&&/^---$$/{f=0;next} !f'

# Blog: src/blog/[post].md -> out/blog/[post]/index.html,
# plus a generated out/blog/index.html from src/blog/index.jinja
POSTS        := $(wildcard $(SRC)/blog/*.md)
POST_TARGETS := $(POSTS:$(SRC)/blog/%.md=$(OUT)/blog/%/index.html)
BLOG_INDEX   := $(OUT)/blog/index.html
BLOG_FEED    := $(OUT)/blog/feed.xml

# All pages, excluding src/templates and the blog index (built by build.py)
PAGES     := $(shell find $(SRC) -name '*.jinja' -not -path '$(SRC)/templates/*' -not -path '$(SRC)/blog/index.jinja' -not -path '$(SRC)/blog/feed.jinja')
TEMPLATES := $(shell find $(SRC)/templates -name '*.jinja')

# src/index.jinja       -> out/index.html
# src/a/index.jinja     -> out/a/index.html
# src/other-page.jinja  -> out/other-page/index.html
NAMES   := $(PAGES:$(SRC)/%.jinja=%)
TARGETS := $(foreach n,$(NAMES),$(if $(filter index,$(notdir $(n))),$(OUT)/$(n).html,$(OUT)/$(n)/index.html))

# src/styles/foo.scss -> out/foo.css. Partials (_foo.scss) are only imported,
# but any .scss change rebuilds every stylesheet.
SCSS_ALL := $(shell find $(STYLES) -name '*.scss')
SCSS     := $(filter-out $(STYLES)/_% %/_%,$(SCSS_ALL))
CSS      := $(SCSS:$(STYLES)/%.scss=$(OUT)/%.css)

.PHONY: all static clean run dev

all: $(TARGETS) $(POST_TARGETS) $(BLOG_INDEX) $(BLOG_FEED) $(CSS)

# Copy static files first. Pages depend on this order-only, so it always
# runs before compiling but doesn't force a rebuild of every page.
static:
	mkdir -p $(OUT)
	cp -R $(STATIC)/. $(OUT)/

$(OUT)/%.css: $(STYLES)/%.scss $(SCSS_ALL) | static
	mkdir -p $(@D)
	$(SASS) -I $(STYLES) $< $@

# Blog posts
$(POST_TARGETS): $(OUT)/blog/%/index.html: $(SRC)/blog/%.md $(TEMPLATES) | static
	mkdir -p $(@D) $(TMP)
	$(FRONT) $< > $(TMP)/$*.yml
	jinja -f yaml -d $(TMP)/$*.yml -D post "$$($(BODY) $< | $(PYTHON) -m markdown -x fenced_code)" -o $@ $(SRC)/templates/blog.jinja

# Post metadata shared by the index and the feed
$(TMP)/posts.yml: $(POSTS)
	mkdir -p $(TMP)
	{ echo 'posts:'; for f in $(POSTS); do s=$$(basename $$f .md); echo "- url: /blog/$$s/"; echo "  stem: $$s"; $(FRONT) $$f | sed 's/^/  /'; done; } > $@

# Blog index: rebuilt whenever any post changes
$(BLOG_INDEX): $(SRC)/blog/index.jinja $(TMP)/posts.yml $(TEMPLATES) | static
	mkdir -p $(@D)
	# jinja-cli only searches the template's own dir, so stage it beside the shared templates
	rm -rf $(TMP)/idx && mkdir -p $(TMP)/idx && cp -R $(SRC)/templates/. $(TMP)/idx/ && cp $< $(TMP)/idx/blog-index.jinja
	jinja -f yaml -d $(TMP)/posts.yml -o $@ $(TMP)/idx/blog-index.jinja

# Atom feed (titles only)
$(BLOG_FEED): $(SRC)/blog/feed.jinja $(TMP)/posts.yml | static
	mkdir -p $(@D)
	jinja -f yaml -d $(TMP)/posts.yml -o $@ $<

# foo.jinja -> foo/index.html
$(OUT)/%/index.html: $(SRC)/%.jinja $(TEMPLATES) | static
	mkdir -p $(@D)
	$(JINJA) -o $@ $<

# index.jinja -> index.html (also covers a/index.jinja -> a/index.html)
$(OUT)/%.html: $(SRC)/%.jinja $(TEMPLATES) | static
	mkdir -p $(@D)
	$(JINJA) -o $@ $<

clean:
	rm -rf $(OUT) $(TMP)

run: all
	python -m http.server -d $(OUT)

dev: all
	$(PYTHON) -c "from livereload import Server; \
	s = Server(); \
	s.setHeader('Cache-Control', 'no-store'); \
	s.watch('src', 'make'); \
	s.watch('static', 'make'); \
	s.watch('Makefile', 'make'); \
	s.serve(root='$(OUT)', port=8000, open_url_delay=1)"
