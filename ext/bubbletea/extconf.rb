# frozen_string_literal: true

require "mkmf"

extension_name = "bubbletea"

def detect_platform
  cpu = RbConfig::CONFIG["host_cpu"]
  os = RbConfig::CONFIG["host_os"]

  arch = case cpu
         when /aarch64|arm64/ then "arm64"
         when /x86_64|amd64/ then "amd64"
         when /arm/ then "arm"
         when /i[3-6]86/ then "386"
         else cpu
         end

  goos = case os
         when /darwin/ then "darwin"
         when /mswin|mingw/ then "windows"
         else "linux"
         end

  "#{goos}_#{arch}"
end

platform = detect_platform
go_lib_dir = File.expand_path("../../go/build/#{platform}", __dir__)

puts "Looking for Go library in: #{go_lib_dir}"

unless File.exist?(File.join(go_lib_dir, "libbubbletea.a"))
  abort <<~ERROR
    Could not find libbubbletea.a for platform #{platform}

    Please build the Go archive first:
      cd go && go build -buildmode=c-archive -o build/#{platform}/libbubbletea.a .

    Or run:
      bundle exec rake go:build
  ERROR
end

go_lib_path = File.join(go_lib_dir, "libbubbletea.a")

# Development and preview Rubies (RUBY_PATCHLEVEL == -1) refuse to load an
# extension that does not export ruby_abi_version. Checked before $LDFLAGS is
# changed, since mkmf cannot link its test programs with the flags below.
check_ruby_abi = macro_defined?("RUBY_DLN_CHECK_ABI", "#include <ruby.h>")

$LDFLAGS << " -L#{go_lib_dir}"
$INCFLAGS << " -I#{go_lib_dir}"

case RbConfig::CONFIG["host_os"]
when /darwin/
  $LDFLAGS << " -Wl,-load_hidden,#{go_lib_path}"
  $LDFLAGS << " -Wl,-exported_symbol,_Init_bubbletea"
  $LDFLAGS << " -Wl,-exported_symbol,_ruby_abi_version" if check_ruby_abi
  $LDFLAGS << " -framework CoreFoundation -framework Security -framework SystemConfiguration"
  $LDFLAGS << " -lresolv"
when /linux/
  $LOCAL_LIBS << " #{go_lib_path}"
  $LDFLAGS << " -Wl,--exclude-libs,ALL"
  $LDFLAGS << " -lpthread -lm -ldl"
  $LDFLAGS << " -lresolv" if find_library("resolv", "res_query")
end

$srcs = [
  "extension.c",
  "program.c",
]

create_makefile("#{extension_name}/#{extension_name}")
