/// Build flavors: `--flavor <name>` + `config/<name>.json`.
enum Flavor {
  dev,
  prod;

  bool get isProd => this == prod;
}
