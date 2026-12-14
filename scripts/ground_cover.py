"""Keep campaign thumbnails consistent with the board's low ground cover."""
from PIL import Image

LOW_DECOR = {57, 58, 59, 135, 136, 137, 138, 161}
SPOTS = ((.03, .42, .38), (.42, .56, .32), (.68, .36, .28))


def composite(picture, sprite, kind, at, position):
    if kind not in LOW_DECOR:
        picture.alpha_composite(sprite, position)
        return
    cell = sprite.width
    for index in range(2 + at % 2):
        x, y, size = SPOTS[(at + index) % len(SPOTS)]
        width = max(1, round(cell * size))
        patch = sprite.resize((width, width), Image.Resampling.LANCZOS)
        picture.alpha_composite(patch, (position[0] + round(x*cell), position[1] + round(y*cell)))
