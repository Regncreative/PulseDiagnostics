#include "collectors/cpu_load.hpp"

#include <cstdlib>
#include <iostream>
#include <vector>

// CI builds Release, where assert() is compiled out; fail loudly instead.
#define CHECK(condition)                                                  \
  do {                                                                    \
    if (!(condition)) {                                                   \
      std::cerr << __FILE__ << ":" << __LINE__ << " CHECK failed: "       \
                << #condition << "\n";                                    \
      std::exit(1);                                                       \
    }                                                                     \
  } while (false)

namespace {

using namespace pulse;

void TestAveragesAreNoProcessors() {
  // The names and their order as Windows returns them on a PC with twelve
  // logical processors.
  const auto load = LogicalProcessorLoad({
      {L"0,0", 1.0},
      {L"0,1", 2.0},
      {L"0,10", 11.0},
      {L"0,11", 12.0},
      {L"0,2", 3.0},
      {L"0,_Total", 50.0},
      {L"_Total", 50.0},
  });
  CHECK((load == std::vector<double>{1.0, 2.0, 3.0, 11.0, 12.0}));
}

void TestProcessorGroupsFollowEachOther() {
  const auto load = LogicalProcessorLoad({
      {L"1,0", 30.0},
      {L"0,2", 20.0},
      {L"1,_Total", 99.0},
      {L"0,10", 25.0},
  });
  CHECK((load == std::vector<double>{20.0, 25.0, 30.0}));
}

void TestValuesStayPercentages() {
  const auto load = LogicalProcessorLoad({{L"0,0", -0.4}, {L"0,1", 100.2}});
  CHECK((load == std::vector<double>{0.0, 100.0}));
}

void TestOtherNamesAreLeftOut() {
  CHECK(LogicalProcessorLoad({}).empty());
  CHECK(LogicalProcessorLoad({{L"", 1.0}, {L",", 1.0}, {L"0,", 1.0},
                              {L",0", 1.0}, {L"0,1x", 1.0}, {L"7", 1.0}})
            .empty());
}

}  // namespace

int main() {
  TestAveragesAreNoProcessors();
  TestProcessorGroupsFollowEachOther();
  TestValuesStayPercentages();
  TestOtherNamesAreLeftOut();
  std::cout << "cpu_load_tests passed\n";
  return 0;
}
