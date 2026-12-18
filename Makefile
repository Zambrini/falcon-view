CXX := xcrun clang++
CPPFLAGS := -std=c++20 -O3 -ffast-math -fblocks -mcpu=native -Wall
falcon: source/renderer.mm $(wildcard source/*.hpp)
	$(CXX) $(CPPFLAGS) -fobjc-arc source/renderer.mm -o falcon -framework Foundation -framework Metal
pathcheck: source/pathcheck.cpp source/flight.hpp source/base.hpp
	$(CXX) $(CPPFLAGS) source/pathcheck.cpp -o pathcheck
flightcheck: source/flightcheck.cpp $(wildcard source/*.hpp)
	$(CXX) $(CPPFLAGS) source/flightcheck.cpp -o flightcheck
