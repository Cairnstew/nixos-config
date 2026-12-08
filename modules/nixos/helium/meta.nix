{
  name = "helium";
  description = "System-level Helium defaults: Chrome Enterprise policies (managed + recommended), force-installed extensions, search and homepage.";
  category = "programs";
  tags = [ "browser" "helium" "chromium" "policies" "extensions" ];
  provides = [ "my.programs.helium" ];
  expects = [ "my.programs.helium (home module installs the browser)" ];
  complexity = "simple";
  tested = true;
  maintainer = "seanc";
}
