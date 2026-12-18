# Homebrew tap

## Install LIRCI on Apple Silicon

```sh
brew tap artgurianov/tap
brew trust --formula artgurianov/tap/lirci
brew install artgurianov/tap/lirci
lirci --version
```

[Set up the dedicated Lima VM](https://github.com/artgurianov/lirci/blob/v0.1.0/docs/getting-started.md) before running jobs. Once the VM is ready, run `lirci doctor`. The [LIRCI release](https://github.com/artgurianov/lirci/releases/tag/v0.1.0) includes a checksummed source archive.

The tap is licensed under [Apache License 2.0](LICENSE).
