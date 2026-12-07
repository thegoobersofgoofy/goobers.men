OUT      := out
SRC      := src
STATIC   := static
STYLES   := $(SRC)/styles
JINJA    := jinja
SASS     := pysassc
PYTHON   ?= python3

# All pages, excluding src/templates
PAGES     := $(shell find $(SRC) -name '*.jinja' -not -path '$(SRC)/templates/*')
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

all: $(TARGETS) $(CSS)

# Copy static files first. Pages depend on this order-only, so it always
# runs before compiling but doesn't force a rebuild of every page.
static:
	mkdir -p $(OUT)
	cp -R $(STATIC)/. $(OUT)/

$(OUT)/%.css: $(STYLES)/%.scss $(SCSS_ALL) | static
	mkdir -p $(@D)
	$(SASS) -I $(STYLES) $< $@

# foo.jinja -> foo/index.html
$(OUT)/%/index.html: $(SRC)/%.jinja $(TEMPLATES) | static
	mkdir -p $(@D)
	$(JINJA) -o $@ $<

# index.jinja -> index.html (also covers a/index.jinja -> a/index.html)
$(OUT)/%.html: $(SRC)/%.jinja $(TEMPLATES) | static
	mkdir -p $(@D)
	$(JINJA) -o $@ $<

clean:
	rm -rf $(OUT)

run: all
	python -m http.server -d $(OUT)

dev: all
	$(PYTHON) -c "from livereload import Server; \
	s = Server(); \
	s.watch('src', 'make'); \
	s.watch('static', 'make'); \
	s.watch('Makefile', 'make'); \
	s.serve(root='$(OUT)', port=8000, open_url_delay=1)"
