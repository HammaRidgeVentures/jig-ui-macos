# Jig Screen. Every target needs the Command Line Tools only.
.PHONY: app install check snapshot film flying-film release

app:        ## build build/Jig Screen.app
	bash scripts/bundle.sh

install:    ## build it, copy it to /Applications, open it
	bash scripts/bundle.sh --install

check:      ## run the checks
	swift run jig-screen-check 2>&1 | grep -v "search path"

snapshot:   ## draw the pictures in docs/, from the sample data and the photos in mock/. It needs Python's Pillow
	swift build 2>&1 | grep -v "search path" || true
	python3 scripts/pictures.py "$$(swift build --show-bin-path)/JigScreen" docs

film:       ## make the video of the screen in docs/, from made-up sessions. It needs ffmpeg, img2webp and Python's Pillow
	swift build 2>&1 | grep -v "search path" || true
	rm -rf build/film && mkdir -p build/film
	"$$(swift build --show-bin-path)/JigScreen" --film build/film
	python3 scripts/film.py build/film docs

flying-film: ## make the video of the flying workbenches in docs/, from made-up sessions. It needs what film needs
	swift build 2>&1 | grep -v "search path" || true
	rm -rf build/flying-film
	"$$(swift build --show-bin-path)/JigScreen" --film build/flying-film --flying
	python3 scripts/flying-film.py build/flying-film docs

release:    ## tag the version in VERSION, publish its source, and point Homebrew at it
	bash scripts/release.sh
