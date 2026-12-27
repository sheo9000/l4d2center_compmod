# Linux x86, SourceMod 1.11 (with submodules), Metamod:Source 1.12, L4D2 HL2SDK.
SM_ROOT ?= ../sourcemod
HL2SDK_ROOT ?= ../hl2sdk-l4d2
MMS_ROOT ?= ../metamod-source

SM := $(SM_ROOT)/public
SDK := $(HL2SDK_ROOT)/public
LIB := $(HL2SDK_ROOT)/lib/linux
TARGET := build/ci_pathing.ext.2.l4d2.so
FLAGS := -m32 -O2 -fPIC -fvisibility=hidden -fno-strict-aliasing -D_GLIBCXX_USE_CXX11_ABI=0 \
 -D_LINUX -DLINUX -DPOSIX -DPLATFORM_POSIX -DCOMPILER_GCC -DHAVE_STDINT_H \
 -DSOURCE_ENGINE=9 -DSE_LEFT4DEAD2=9 -I. -I$(SM) -I$(SM)/extensions \
 -I$(SM_ROOT)/sourcepawn/include -I$(SM_ROOT)/sourcepawn -I$(SM)/amtl -I$(SM)/amtl/amtl \
 -I$(MMS_ROOT)/core -I$(MMS_ROOT)/core/sourcehook \
 -I$(HL2SDK_ROOT)/game/shared -I$(SDK) -I$(SDK)/tier0 -I$(SDK)/tier1 -I$(HL2SDK_ROOT)/common $(EXTRA_FLAGS)
OBJECTS := build/extension.o build/smsdk_ext.o build/detours.o build/asm.o \
 $(addprefix build/ud_,$(addsuffix .o,udis86 decode itab syn syn-att syn-intel))

.PHONY: all
all: $(TARGET)
build:
	mkdir -p $@
build/extension.o: extension.cpp extension.h smsdk_config.h | build
	$(CXX) $(FLAGS) -std=c++17 -c $< -o $@
build/smsdk_ext.o: $(SM)/smsdk_ext.cpp smsdk_config.h | build
	$(CXX) $(FLAGS) -std=c++17 -c $< -o $@
build/detours.o: $(SM)/CDetour/detours.cpp extension.h smsdk_config.h | build
	$(CXX) $(FLAGS) -std=c++17 -c $< -o $@
build/asm.o: $(SM)/asm/asm.c | build
	$(CC) $(FLAGS) -c $< -o $@
build/ud_%.o: $(SM)/libudis86/%.c | build
	$(CC) $(FLAGS) -DHAVE_STRING_H=1 -c $< -o $@
$(TARGET): $(OBJECTS)
	$(CXX) -m32 $(EXTRA_FLAGS) -shared -s -Wl,--no-undefined -Wl,--exclude-libs,ALL \
	 $^ $(LIB)/tier1_i486.a -L$(LIB) -lvstdlib_srv -ltier0_srv -o $@
