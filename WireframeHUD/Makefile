APP_NAME := WireframeHUD
BUILD := build
APP := $(BUILD)/$(APP_NAME).app
CONTENTS := $(APP)/Contents
BIN := $(CONTENTS)/MacOS/$(APP_NAME)

VTERM_PREFIX := $(shell brew --prefix libvterm 2>/dev/null)

OBJC_SRCS := $(shell find Sources -name '*.m' | sort)
C_SRCS := $(shell find Sources -name '*.c' | sort)
SHADERS := Sources/Shaders/ShaderCommon.metal \
           Sources/Shaders/Particles.metal \
           Sources/Shaders/Wireframe.metal \
           Sources/Shaders/TextSDF.metal \
           Sources/Shaders/Post.metal

CFLAGS := -fobjc-arc -O2 -Wall -Wextra -Wno-unused-parameter \
          -mmacosx-version-min=26.0 \
          -ISources -ISources/Text -ISources/Feeds -ISources/Mesh -ISources/Terminal \
          -I$(VTERM_PREFIX)/include
LDFLAGS := -framework Cocoa -framework Metal -framework MetalKit \
           -framework QuartzCore -framework CoreText -framework CoreGraphics \
           -framework IOKit \
           -L$(VTERM_PREFIX)/lib -lvterm

.PHONY: all run clean

all: $(BIN)

$(BIN): $(OBJC_SRCS) $(C_SRCS) $(SHADERS) Resources/Info.plist Makefile
	@test -d "$(VTERM_PREFIX)/include" || { echo "libvterm not found — run: brew install libvterm"; exit 1; }
	@mkdir -p $(CONTENTS)/MacOS $(CONTENTS)/Resources/Shaders
	cp Resources/Info.plist $(CONTENTS)/Info.plist
	cp $(SHADERS) $(CONTENTS)/Resources/Shaders/
	clang $(CFLAGS) $(OBJC_SRCS) $(C_SRCS) -o $(BIN) $(LDFLAGS)

run: all
	$(BIN)

clean:
	rm -rf $(BUILD)
