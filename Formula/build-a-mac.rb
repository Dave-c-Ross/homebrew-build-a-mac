class BuildAMac < Formula
  desc "Rebuild a Mac from one YAML file: oh-my-zsh aliases, env, scripts, brew packages"
  homepage "https://github.com/Dave-c-Ross/homebrew-build-a-mac"
  # Replace OWNER, the tag and the sha256 when you publish a release
  # (see README.md, "Publishing").
  url "https://github.com/Dave-c-Ross/homebrew-build-a-mac/archive/refs/tags/v0.1.0.tar.gz"
  sha256 "75268010b059c35c856d3069d97d07fe75a1e5ead87de4ee419df93b74b9ce50"
  license "MIT"
  head "https://github.com/Dave-c-Ross/homebrew-build-a-mac.git", branch: "main"

  depends_on :macos
  depends_on "yq"

  def install
    inreplace "bin/build-a-mac", "@PKGSHARE@", pkgshare
    bin.install "bin/build-a-mac"
    pkgshare.install "share/build-a-mac/config.example.yaml"
    pkgshare.install "share/build-a-mac/occ.zsh"
  end

  def caveats
    <<~EOS
      Homebrew cannot write to your home directory while installing, so finish with:

        build-a-mac init     # creates ~/.config/build-a-mac/config.yaml
        build-a-mac apply    # writes your oh-my-zsh file and scripts

      Restore an existing config instead of `init` by pointing
      BUILD_A_MAC_CONFIG at it (see README).
    EOS
  end

  test do
    (testpath/"omz").mkpath
    (testpath/"config.yaml").write <<~YAML
      aliases:
        gs: "git status"
      scripts:
        hi:
          inline: echo hi
    YAML
    ENV["BUILD_A_MAC_CONFIG"] = testpath/"config.yaml"
    ENV["BUILD_A_MAC_DATA"] = testpath/"data"
    ENV["ZSH_CUSTOM"] = testpath/"omz"

    system bin/"build-a-mac", "apply", "--no-brew"
    assert_match "alias gs='git status'", (testpath/"omz/build-a-mac.zsh").read
    assert_equal "hi", shell_output(testpath/"data/bin/hi").strip

    (testpath/"kube").mkpath
    (testpath/"kube/kubeconfig_dev.yaml").write("")
    out = shell_output("zsh -c 'source #{testpath}/omz/build-a-mac.zsh; OCC_KUBE_DIR=#{testpath}/kube occ -l'")
    assert_match "dev", out
  end
end
