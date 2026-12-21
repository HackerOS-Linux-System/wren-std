import "wren-package" for WrenPackage, Dependency

class Package is WrenPackage {
  construct new() {}
  name { "std" }
  dependencies { [] }
}

Package.new().default()
