// The release Hermes VM runs optimized bytecode. Expose one monotonic clock.
#include <hermes/hermes.h>
#include <jsi/jsi.h>
#include <chrono>
#include <fstream>
#include <iostream>
#include <iterator>

namespace jsi = facebook::jsi;

int main(int argc, char** argv) {
  if (argc != 2) return 2;
  try {
    std::ifstream file(argv[1], std::ios::binary);
    if (!file) return 2;
    std::string code{std::istreambuf_iterator<char>{file}, {}};
    auto rt = facebook::hermes::makeHermesRuntime();
    auto timer = jsi::Function::createFromHostFunction(
      *rt, jsi::PropNameID::forAscii(*rt, "__now"), 0,
      [](auto&, const auto&, const auto*, size_t) {
        const auto t = std::chrono::steady_clock::now().time_since_epoch();
        return jsi::Value(std::chrono::duration<double, std::milli>(t).count());
      });
    rt->global().setProperty(*rt, "__now", std::move(timer));
    rt->evaluateJavaScript(std::make_shared<jsi::StringBuffer>(std::move(code)), "suite.hbc");
    std::cout << rt->global().getProperty(*rt, "__report").asString(*rt).utf8(*rt);
  } catch (const std::exception& err) {
    std::cerr << err.what() << '\n';
    return 1;
  }
}
