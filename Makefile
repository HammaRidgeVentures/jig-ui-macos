# Jig Screen. Every target needs the Command Line Tools only.
.PHONY: app install check snapshot film release

app:        ## build build/Jig Screen.app
	bash scripts/bundle.sh

install:    ## build it, copy it to /Applications, open it
	bash scripts/bundle.sh --install

check:      ## run the checks
	swift run jig-screen-check 2>&1 | grep -v "search path"

snapshot:   ## draw the pictures in docs/, from the sample data
	swift build 2>&1 | grep -v "search path" || true
	"$$(swift build --show-bin-path)/JigScreen" --snapshot docs/screen.png --no-queue
	"$$(swift build --show-bin-path)/JigScreen" --snapshot docs/screen-jig.png
	"$$(swift build --show-bin-path)/JigScreen" --snapshot docs/inbox.png --inbox
	"$$(swift build --show-bin-path)/JigScreen" --snapshot docs/panel-12.png --no-queue --agents 12
	sips --cropOffset 325 2150 -c 1440 700 docs/panel-12.png >/dev/null   # the panel only, from a Retina picture

film:       ## make the video of the screen in docs/, from made-up sessions. It needs ffmpeg and Python's Pillow
	swift build 2>&1 | grep -v "search path" || true
	rm -rf build/film && mkdir -p build/film
	"$$(swift build --show-bin-path)/JigScreen" --film build/film
	python3 scripts/film.py build/film docs

release:    ## tag the version in VERSION, publish its source, and point Homebrew at it
	bash scripts/release.sh
