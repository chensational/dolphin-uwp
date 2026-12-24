#pragma once

#include <string>

namespace Melee
{
enum class Version
{
  NTSC,
  TwentyXX,
  UPTM,
  MEX,
  OTHER,
};
}

namespace Slippi
{
enum class Chat
{
  On,  // not ON/OFF: the UWP build ends up with a stray OFF macro
  DirectOnly,
  Off
};

struct Config
{
  Melee::Version melee_version;
  bool oc_enable = true;
  float oc_factor = 1.0f;
  std::string slippi_input = "";
};
}  // namespace Slippi
