/** `qxl`, or `qxl2` to `qxl4` for several screens: the only displays that speak SPICE. */
export const hasSpice = (display: string): boolean => /^qxl[2-4]?$/.test(display);
