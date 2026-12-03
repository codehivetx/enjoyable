Enjoyable is an application for Mac OS X which allows you to use
controller inputs like a mouse or keyboard.

If you've ever played a video game which only supports mouse and
keyboard input but you want to use a joystick or gamepad, then
Enjoyable will help you do that.

Enjoyable supports

 * Mapping gamepad and joystick buttons to keyboard and mouse actions
 * Fine control over mouse movement and scrolling using analog axis
   inputs
 * Automatic and dynamic switching between different input mappings
 * Downloading and sharing input presets for different applications
 * Modern OS X features like resume and automatic termination
 * Support for MFi controllers, like Steelseries' Nimbus

Enjoyable is free software written by Joe Wreschnig and is based on
the Enjoy codebase written by [Yifeng Huang](http://nongraphical.com)
and [Sam McCall](http://abstractable.net/enjoy/).  It has been trivially modernized and modestly enhanced by Shawn Allen, to better support MFi controllers.

[Steven R. Loomis](https://srl295.github.io) (Code Hive Tx, LLC) made an agentic update to macOS 27 and aarch64.

## How to Use

To start, just press a button on your joystick or gamepad, then press
the key you want to map it for. Then press the ▶ button and switch
back to your game. For more details, Enjoyable has a in-application
manual available in Help Viewer via `⌘?`.

Enjoyable works by sending input events, like keypresses and mouse movement, to other applications on your Mac. On recent versions of macOS you must grant Enjoyable **two** separate permissions in **System Settings → Privacy & Security** (formerly Security & Privacy):

 * **Input Monitoring** — to *read* your controller / HID devices: enable Enjoyable. (Without it, no input devices are detected.)
 * **Accessibility** — to *send* synthesized keypresses and mouse events to other apps: enable Enjoyable. (Without it, events aren't posted to other applications.)

Both are required. If you changed Enjoyable's code-signing identity or rebuilt it, remove and re-add it in both lists. You can also open these panes directly with this command:

```shell
open "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent"
open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
```

## Requirements

* Mac OS X 27+ (thus Apple Silicon)
* One or more HID-compatible (e.g. USB or Bluetooth) input devices

## Building

Open `Enjoyable.xcodeproj` in Xcode and build the `Enjoyable` target
(press ⌘B in Xcode). The app runs on macOS 27+.

## License

Copyright 2026 Code Hive Tx, LLC
          2013 Joe Wreschnig  
          2012 Yifeng Huang  
          2009 Sam McCall, University of Otago

Permission is hereby granted, free of charge, to any person obtaining
a copy of this software and associated documentation files (the
"Software"), to deal in the Software without restriction, including
without limitation the rights to use, copy, modify, merge, publish,
distribute, sublicense, and/or sell copies of the Software, and to
permit persons to whom the Software is furnished to do so, subject to
the following conditions:

The above copyright notice and this permission notice shall be
included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.
IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY
CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT,
TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE
SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

The joystick icon is from the Tango icon set and is public domain.
