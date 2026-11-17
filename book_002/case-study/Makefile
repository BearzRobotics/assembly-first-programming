# The running case study of Book 2: curl, pinned and built in three ways.
#   make          fetch (if needed), verify, configure and build the three variants under out/
#   make test     check that each variant runs (check_case_study.py)
#   make clean    remove out/ (the downloaded tarball and the unpacked source in src/ are kept; make distclean removes them too)
# Variants (all static, one binary containing libcurl; HTTP and FILE only; see PINNED.md for why):
#   sym       -O2 -g     "with symbols": the answer key; nm and gdb work with names
#   stripped  -O2, -s    "as shipped": no symbols; what you meet in the field
#   o0        -O0 -g     "unoptimized": the compiler's most literal translation
VERSION := 8.23.0
SHA256  := e3de77cfa6367083c776a26647fc9f633b538c06c3baa73d931a252ac8f72b49
URL     := https://curl.se/download/curl-$(VERSION).tar.gz
SRC     := src/curl-$(VERSION)
VARIANTS := sym stripped o0
CFLAGS_sym      := -O2 -g
LDFLAGS_sym     :=
CFLAGS_stripped := -O2
LDFLAGS_stripped := -s
CFLAGS_o0       := -O0 -g
LDFLAGS_o0      :=
JOBS ?= $(shell nproc)

CONFIGURE_FLAGS := --disable-shared --enable-static \
  --without-ssl --without-zlib --without-brotli --without-zstd --without-libpsl --without-nghttp2 --without-nghttp3 \
  --without-ngtcp2 --without-quiche --without-libidn2 --without-librtmp --without-libssh2 --without-libssh \
  --disable-ldap --disable-ldaps --disable-rtsp --disable-dict --disable-telnet --disable-pop3 --disable-imap \
  --disable-smtp --disable-gopher --disable-mqtt --disable-tftp --disable-ftp --disable-smb --disable-ntlm \
  --disable-manual --disable-docs --disable-ipv6 --disable-threaded-resolver --disable-hsts --disable-alt-svc \
  --disable-websockets --disable-unix-sockets --disable-ares

# keep the configure results between runs (make would otherwise delete them as intermediate files)
.SECONDARY:

.PHONY: all test test-ghidra clean distclean fetch
all: $(VARIANTS:%=out/%/src/curl)

fetch: src/curl-$(VERSION).tar.gz
src/curl-$(VERSION).tar.gz:
	mkdir -p src
	curl -sSL -o $@ $(URL)
	echo "$(SHA256)  $@" | sha256sum -c

$(SRC)/configure: src/curl-$(VERSION).tar.gz
	echo "$(SHA256)  $<" | sha256sum -c
	cd src && tar xzf curl-$(VERSION).tar.gz
	touch $@

out/%/config.status: $(SRC)/configure
	mkdir -p out/$*
	cd out/$* && CFLAGS="$(CFLAGS_$*)" LDFLAGS="$(LDFLAGS_$*)" ../../$(SRC)/configure $(CONFIGURE_FLAGS) > configure.log 2>&1

out/%/src/curl: out/%/config.status
	$(MAKE) -C out/$* -j$(JOBS) > out/$*/make.log 2>&1

test: all
	python3 -I check_case_study.py

test-ghidra: all
	python3 -I check_case_study.py --ghidra


clean:
	rm -rf out

distclean: clean
	rm -rf src
