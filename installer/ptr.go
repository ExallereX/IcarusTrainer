package main

import "unsafe"

func unsafePtr(p *uint32) unsafe.Pointer   { return unsafe.Pointer(p) }
func unsafePtr16(p *uint16) unsafe.Pointer { return unsafe.Pointer(p) }
