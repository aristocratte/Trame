/** The display of a virtual machine, as Proxmox writes it: `std`, `serial0`, `qxl2`… */
export const hasSpice = (display: string): boolean => /^(qxl\d?|virtio|virtio-gl|none)$/.test(display) && display.startsWith("qxl");
