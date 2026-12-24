require "json"

class Lirci < Formula
  include Language::Python::Virtualenv

  desc "Agent-native local CI with verifiable job reuse on Apple Silicon"
  homepage "https://lirci.artgurianov.com"
  url "https://github.com/ArtGurianov/lirci/releases/download/v0.8.0/lirci-0.8.0.tar.gz"
  version "0.8.0"
  sha256 "fbbcfa68a7765f3bec48f66648d9dbdfffb52efbecaa37d40bd02f6747e1fa5e"
  license "Apache-2.0"

  depends_on :macos
  depends_on arch: :arm64
  depends_on "gh"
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
    assert_match "--squash-last", shell_output("#{bin}/lirci batch plan --help")
    assert_match "--trusted-code", shell_output("#{bin}/lirci batch review --help")

    (testpath/"scripts/ci-local").mkpath
    (testpath/"scripts/ci-local/lirci.json").write JSON.generate({
      schema: 1, workflow: "workflow.yml", tools: {}, worker_image: "sha256:" + ("a" * 64),
      service_images: {}, resource_label: "formula", repository: "fixture/synthetic",
      guest_docker: false, cache: "", reuse: [],
    })
    (testpath/"lirci.yml").write <<~YAML
      schema: 1
      adapter: scripts/ci-local/lirci.json
      profiles:
        fast:
          parallel: 4
    YAML
    assert JSON.parse(shell_output("#{bin}/lirci config validate")).fetch("valid")
    system git, "add", "lirci.yml", "scripts/ci-local/lirci.json"
    system git, "-c", "core.hooksPath=/dev/null", "-c", "commit.gpgsign=false",
                "-c", "user.name=Formula Test", "-c", "user.email=formula@example.invalid",
                "commit", "--quiet", "-m", "Record the synthetic manifest"
    launcher = shell_output("#{git} rev-parse HEAD").strip
    File.write(testpath/"lirci.yml", "invalid working tree")
    manifest_args = "--launcher #{launcher} --manifest lirci.yml --profile fast"
    resolved = JSON.parse(shell_output("#{bin}/lirci config show --resolved #{manifest_args} --parallel 1"))
    assert_equal({ "value" => 1, "source" => "cli" }, resolved.fetch("settings").fetch("parallel"))
    compat = "#{bin}/lirci compat plan --repo . --head #{launcher} --base #{sha} --event workflow_dispatch"
    assert_equal JSON.parse(shell_output("#{compat} --launcher #{launcher}")),
                 JSON.parse(shell_output("#{compat} #{manifest_args}"))

    # Verify packaged VM templates and MCP stdio JSON-RPC handshake
    vm_out = JSON.parse(shell_output(
      "#{bin}/lirci vm init --dry-run --profile rosetta " \
      "--image-path releases/noble/release-20261213/ubuntu-24.04-server-cloudimg-arm64.img " \
      "--image-sha256 #{"d" * 64}"
    ))
    assert vm_out.fetch("dry_run")
    assert_equal "rosetta", vm_out.fetch("profile")

    mcp_in = %({"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26"}}\n{"jsonrpc":"2.0","id":2,"method":"tools/list"}\n)
    mcp_out = pipe_output("#{bin}/lirci mcp", mcp_in, 0)
    lines = mcp_out.lines.map { |l| JSON.parse(l) }
    assert_equal version.to_s, lines[0].dig("result", "serverInfo", "version")
    assert_equal 8, lines[1].dig("result", "tools").length
  end
end
