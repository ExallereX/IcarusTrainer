//go:build windows

package main

import "syscall"

func enableANSI() {
	k32 := syscall.NewLazyDLL("kernel32.dll")
	getStd := k32.NewProc("GetStdHandle")
	getMode := k32.NewProc("GetConsoleMode")
	setMode := k32.NewProc("SetConsoleMode")
	setTitle := k32.NewProc("SetConsoleTitleW")
	h, _, _ := getStd.Call(uintptr(0xFFFFFFF5)) // STD_OUTPUT_HANDLE
	var mode uint32
	getMode.Call(h, uintptr(unsafePtr(&mode)))
	setMode.Call(h, uintptr(mode|0x0004)) // ENABLE_VIRTUAL_TERMINAL_PROCESSING
	t, _ := syscall.UTF16PtrFromString("IcarusTrainer Installer")
	setTitle.Call(uintptr(unsafePtr16(t)))
}

