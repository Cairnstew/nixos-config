{
  name = "llm";
  description = "Declarative local-LLM surface: colibrì backend and a llama-swap gateway that starts models on demand and unloads them when idle";
  category = "services";
  tags = [ "llm" "ai" "colibri" "llama-swap" "inference" "models" ];
  provides = [ "my.llm" ];
  expects = [ ];
  complexity = "medium";
  tested = true;
  maintainer = "seanc";
  homepage = "https://github.com/JustVugg/colibri";
  upstream = {
    repo = "https://github.com/JustVugg/colibri";
    mode = "wrapped";
    flakeInput = "colibri";
  };
}
