local M = {}
function M.new(root, dir)
    local canvas = lv_canvas_create(root, 120, 120, LV_IMG_CF_TRUE_COLOR)
    lv_img_set_size_mode(canvas, LV_IMG_SIZE_MODE_REAL)
    lv_img_set_zoom(canvas, 512)
    lv_obj_set_align(canvas, LV_ALIGN_CENTER, 0, 0)
    local pixels = viper.buf(28800)
    local delta = viper.buf(28800)
    local apply_delta = viper.compile_c([[
        int32_t restore(uint16_t *frame, uint16_t *change, int32_t mode) {
            int32_t i = 0;
            if (mode == 1) {
                for (i = 0; i < 14400; i++) { frame[i] = frame[i] ^ change[i]; }
            } else {
                for (i = 0; i < 14400; i++) { frame[i] = frame[i] + change[i]; }
            }
            return 0;
        }
    ]])
    local stream, count, position
    local player = {}
    function player:close()
        if stream then stream:close(); stream = nil end
    end
    function player:step()
        if not stream then return end
        if position == count then
            stream:seek("set", 2)
            position = 0
        end
        local mode, length = string.unpack("<BI2", assert(stream:read(3)))
        local block = assert(zlib.inflate(assert(stream:read(length))))
        assert(#block == 28800, "Invalid bird frame")
        if mode == 0 then
            pixels:from_string(block)
        else
            delta:from_string(block)
            apply_delta(pixels, delta, mode)
        end
        lv_canvas_frame_begin(canvas)
        lv_canvas_blit_rgb565(canvas, 0, 0, 120, 120, pixels:to_string(), {full_rewrite = true})
        lv_canvas_frame_end(canvas)
        position = position + 1
    end
    function player:open(bird)
        self:close()
        stream = assert(file.open(dir .. "/birds/" .. bird .. ".cbw", "r"))
        count = string.unpack("<I2", assert(stream:read(2)))
        position = 0
        self:step()
    end
    return player
end
return M
