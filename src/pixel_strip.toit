// Copyright (C) 2021 Toitware ApS. All rights reserved.
// Use of this source code is governed by an MIT-style license that can be
// found in the LICENSE file.

import .uart
import .i2s
import .rmt
import bitmap show blit
import gpio

export I2sPixelStrip UartPixelStrip

/**
A driver that sends data to attached WS2812B LED strips, sometimes
  called Neopixel.
*/

abstract class PixelStrip:
  pixels_/int := ?
  bytes-per-pixel_ := ?
  inter_ := ?

  inter-1_ := ?
  inter-2_ := ?
  inter-3_ := null

  /// The number of pixels in the strip.
  pixels->int: return pixels_

  constructor .pixels_/int --bytes-per-pixel=3:
    bytes-per-pixel_ = bytes-per-pixel
    inter_ = ByteArray pixels_ * bytes-per-pixel_
    inter-1_ = inter_[1..]
    inter-2_ = inter_[2..]
    if bytes-per-pixel > 3: inter-3_ = inter_[3..]

  /**
  Constructs a pixel-strip class controlling the strip with the UART peripheral.

  Normally you need to invert the TX pin of a UART to use it for
    WS2812B LED strips. The $invert-pin is therefore set by default.
    You may also need a level shifter to
    convert from 3.3V to 5V.  If your level shifter also inverts
    the pin you can disable the inverted pin support with $invert-pin.
  If your strip is RGB (24 bits per pixel), leave $bytes-per-pixel at 3.
    For SK8612 RGBW strips (usually with natural or warm white) specify
    $bytes-per-pixel as 4.
  Because of the high baud rate, the system will default to running
    the UART with a high priority.  However your ESP32 may not have
    the interrupt resources for that, in which case an exception will
    be thrown.  In this case, set $high-priority to false.

  # Note
  You must update the whole strip.  If your strip has 15 pixels
    it is not supported to call this constructor with $pixels of 11 in
    order to update only the first 11 pixels.  This is likely to cause
    color errors on the 12th pixel.

  The $pin is a GPIO number. Passing a $gpio.Pin is deprecated; provide the integer
    GPIO number instead.
  */
  // __TYPE-MIGRATION__ pin: gpio.Pin. Deprecated. Provide an integer instead.
  // __TYPE-MIGRATION__ pin: int
  constructor.uart pixels/int --pin/any --invert-pin/bool=true --bytes-per-pixel/int=3 --high-priority/bool?=null:
    return UartPixelStrip_ pixels --pin=pin --invert-pin=invert-pin --bytes-per-pixel=bytes-per-pixel --high-priority=high-priority

  /**
  Constructs a pixel-strip class controlling the strip with the I2S peripheral.

  If your strip is RGB (24 bits per pixel), leave $bytes-per-pixel at
    3. For RGB+WW (warm white) strips with 32 bits per pixel, specify
    $bytes-per-pixel as 4.

  The $pin is a GPIO number. Passing a $gpio.Pin is deprecated; provide the integer
    GPIO number instead.
  */
  // __TYPE-MIGRATION__ pin: gpio.Pin. Deprecated. Provide an integer instead.
  // __TYPE-MIGRATION__ pin: int
  constructor.i2s pixels/int --pin/any --bytes-per-pixel/int=3:
    return I2sPixelStrip pixels --pin=pin --bytes-per-pixel=bytes-per-pixel

  /**
  Constructs a pixel-strip class controlling the strip with the RMT peripheral.

  The UART driver is generally more tested and should be faster, but if you are running out
    of UART peripherals the RMT should work fine. It is, probably, also the better choice for
    few pixels.

  By default, the driver uses the most reliable configuration of the chip:
  - ESP32-S3: DMA with a buffer of 3KB of internal RAM. Only one RMT output of the
    chip can use DMA. If it is already in use, the strip uses one memory block.
  - ESP32: 4 of the 8 memory blocks, or 2 or 1 if there aren't enough left.
  - Other variants: 1 memory block.

  With only one memory block, frames can be damaged while Wi-Fi is active or
    other code runs. More memory gives the encoder additional time to service
    interrupts.

  Use $memory-block-count to choose the number of memory blocks. The strip then
    doesn't use DMA, and the constructor throws if the blocks aren't available.
    The blocks are shared with other RMT users. The maximum is 8 on the ESP32
    and lower on other variants.

  If your strip is RGB (24 bits per pixel), leave $bytes-per-pixel at
    3.  For RGB+WW (warm white) strips with 32 bits per pixel, specify
    $bytes-per-pixel as 4.

  The $pin is a GPIO number. Passing a $gpio.Pin is deprecated; provide the integer
    GPIO number instead.
  */
  // __TYPE-MIGRATION__ pin: gpio.Pin. Deprecated. Provide an integer instead.
  // __TYPE-MIGRATION__ pin: int
  constructor.rmt pixels/int --pin/any --bytes-per-pixel/int=3 --memory-block-count/int?=null:
    return RmtEncodingPixelStrip_ pixels
        --pin=pin
        --bytes-per-pixel=bytes-per-pixel
        --memory-block-count=memory-block-count

  /**
  Takes three or four byte arrays of pixel values (depending on the number of
    bytes per pixel passed to the constructor) and outputs them to the
    strip.  The byte arrays should have the same size as $pixels.
  Data is copied out of the byte arrays, so you can reuse them for the next
    frame.
  All backends insert the reset interval the pixel hardware needs to detect
    the start of the next frame, so no pause is needed between calls.
  The RMT backend returns once the frame has been transmitted.
  The UART and I2S backends return when the data is buffered. Preparing the
    next frame can overlap transmission of the previous one. Closing a UART
    or I2S strip drains pending output.
  */
  output red/ByteArray green/ByteArray blue/ByteArray white/ByteArray?=null -> none:
    if white == null and bytes-per-pixel_ >= 4: throw "INVALID_ARGUMENT"
    if white != null and bytes-per-pixel_ < 4: throw "INVALID_ARGUMENT"
    if red.size < pixels_ or green.size < pixels_ or blue.size < pixels_ or (white and white.size < pixels_): throw "INVALID_ARGUMENT"
    // Interleave red, green, blue, and white.
    blit green inter_   pixels_ --destination-pixel-stride=bytes-per-pixel_
    blit red   inter-1_ pixels_ --destination-pixel-stride=bytes-per-pixel_
    blit blue  inter-2_ pixels_ --destination-pixel-stride=bytes-per-pixel_
    if white:
      blit white inter-3_ pixels_ --destination-pixel-stride=bytes-per-pixel_
    output-interleaved inter_

  /**
  Takes one byte array of pixel values, interleaved in GRB order, or
    GRBW order for strips with 4 bytes per pixel.
    bytes per pixel passed to the constructor) and outputs them to the
    strip.  The byte arrays should have the same size as $pixels.
  Data is copied out of the byte array, so you can reuse it for the next
    frame.
  As with $output, no pause is needed between calls.
  */
  abstract output-interleaved interleaved-data/ByteArray -> none

  abstract close -> none
  abstract is-closed -> bool
