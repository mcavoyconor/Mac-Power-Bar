# frozen_string_literal: true

# Homebrew only finds this once it is copied to the "homebrew-tap" repo.
class PowerWidget < Formula
  desc "Menu bar app showing live charger, battery and Mac power use"
  homepage "https://github.com/mcavoyconor/Mac-Power-Widget"
  url "https://github.com/mcavoyconor/Mac-Power-Widget.git", tag: "v1.0"
  license "MIT"

  depends_on arch: :arm64
  depends_on macos: :sequoia

  def install
    system "./build.sh", "bundle", buildpath/"bundle", *std_swift_args
    prefix.install "bundle/Power Widget.app"
  end

  def caveats
    <<~EOS
      To add Power Widget to Applications, or update it there after an upgrade,
      quit it if it is running, then run:
        rm -rf "/Applications/Power Widget.app"
        cp -R "#{opt_prefix}/Power Widget.app" /Applications/
    EOS
  end

  test do
    system "codesign", "--verify", "--strict", prefix/"Power Widget.app"
  end
end
