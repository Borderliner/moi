file(READ "${INPUT}" code HEX)
string(REGEX REPLACE "([0-9a-f][0-9a-f])" "0x\\1," code "${code}")
file(WRITE "${INPUT}.h" "static const unsigned char ${NAME}_${FORMAT}[] = {${code}};\n")
