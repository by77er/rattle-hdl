# Prints a flat binary as the words a memory holds: one 32-bit word a line, in hexadecimal, lowest place first.
import sys

with open(sys.argv[1], "rb") as file:
    image = file.read()
image += b"\0" * ((-len(image)) % 4)
for at in range(0, len(image), 4):
    print("%08x" % int.from_bytes(image[at:at + 4], "little"))
