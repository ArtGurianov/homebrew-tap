require "json"

class Lirci < Formula
  include Language::Python::Virtualenv

  desc "Commit-bound local CI diagnostics on Apple Silicon"
  homepage "https://github.com/artgurianov/lirci"
  url "https://github.com/ArtGurianov/lirci/releases/download/v0.4.0/lirci-0.4.0.tar.gz"
  version "0.4.0"
  sha256 "a9d2aca24d1b74e0a60199c4c6e5f469577f60d0b29d5c2eee36031281732f86"
  license "Apache-2.0"

  depends_on :macos
  depends_on arch: :arm64
  depends_on "git"
  depends_on "libyaml"
  depends_on "lima"
  depends_on "python@3.14"

  resource "setuptools" do
    url "https://files.pythonhosted.org/packages/e1/c6/76dc613121b793286a3f91621d7b75a2b493e0390ddca50f11993eadf192/setuptools-82.0.0-py3-none-any.whl"
    sha256 "70b18734b607bd1da571d097d236cfcfacaf01de45717d59e6e04b96877532e0"
  end

  resource "cython" do
    url "https://files.pythonhosted.org/packages/91/85/7574c9cd44b69a27210444b6650f6477f56c75fee1b70d7672d3e4166167/cython-3.2.4.tar.gz"
    sha256 "84226ecd313b233da27dc2eb3601b4f222b8209c3a7216d8733b031da1dc64e6"
  end

  resource "pyyaml" do
    url "https://files.pythonhosted.org/packages/05/8e/961c0007c59b8dd7729d542c61a4d537767a59645b82a0b521206e1e25c2/pyyaml-6.0.3.tar.gz"
    sha256 "d76623373421df22fb4cf8817020cbb7ef15c725b9d5e45f17e189bfc384190f"
  end

  def install
    python = Formula["python@3.14"].opt_bin/"python3.14"
    python_include = Utils.safe_popen_read(python, "-c", "import sysconfig; print(sysconfig.get_path('include'))").strip
    ENV.prepend_path "CPATH", python_include
    ENV.prepend_path "CPATH", Formula["libyaml"].opt_include
    ENV.prepend_path "LIBRARY_PATH", Formula["libyaml"].opt_lib
    venv = virtualenv_create(libexec, python)
    %w[setuptools cython pyyaml].each do |dependency|
      venv.pip_install resource(dependency), build_isolation: false
    end
    venv.pip_install_and_link buildpath, build_isolation: false
    pkgshare.install "demo", "vm", "LICENSE"
  end

  test do
    assert_equal version.to_s, shell_output("#{bin}/lirci --version").strip

    (testpath/"workflow.yml").write <<~YAML
      name: Formula smoke
      on: workflow_dispatch
      jobs:
        lint:
          runs-on: ubuntu-latest
          steps:
            - run: echo ok
    YAML
    git = Formula["git"].opt_bin/"git"
    system git, "init", "--quiet"
    system git, "add", "workflow.yml"
    system git, "-c", "core.hooksPath=/dev/null", "-c", "commit.gpgsign=false",
                "-c", "user.name=Formula Test", "-c", "user.email=formula@example.invalid",
                "commit", "--quiet", "-m", "Plan an offline synthetic workflow"
    sha = shell_output("#{git} rev-parse HEAD").strip
    result = JSON.parse(shell_output("#{bin}/lirci plan --repo . --sha #{sha} --workflow workflow.yml"))
    assert_equal ["lint"], result.fetch("jobs").map { |job| job.fetch("id") }
    assert_match "compat", shell_output("#{bin}/lirci --help")
    assert_match "warm", shell_output("#{bin}/lirci cache --help")
  end
end
