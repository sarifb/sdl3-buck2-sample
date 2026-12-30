set(FETCHCONTENT_BASE_DIR "${CMAKE_CURRENT_LIST_DIR}/../build/deps")
include("${CMAKE_CURRENT_LIST_DIR}/dependencies.cmake")
configure_file("${CMAKE_CURRENT_LIST_DIR}/../build.gradle"
  "${FETCHCONTENT_BASE_DIR}/SDL/android-project/app/build.gradle" COPYONLY)
