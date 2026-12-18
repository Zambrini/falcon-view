"""Contact sheets of locally rendered frames, for review only."""
import sys
from pathlib import Path
from PIL import Image, ImageDraw
def sheet(tag,width=480,columns=3):
    paths=sorted(Path('study').glob(tag+'-*.ppm'))
    assert paths,tag
    width=min(width,1920//columns,16*((1080//((len(paths)+columns-1)//columns)-16)//9))
    height=width*9//16
    canvas=Image.new('RGB',(columns*width,(height+16)*((len(paths)+columns-1)//columns)))
    text=ImageDraw.Draw(canvas)
    for i,path in enumerate(paths):
        with Image.open(path) as image:
            p=i%columns*width,i//columns*(height+16)
            canvas.paste(image.resize((width,height),Image.Resampling.LANCZOS),p)
            text.text((p[0]+5,p[1]+height+1),path.stem,'white')
    canvas.save('study/'+tag+'.jpg',quality=94)
if __name__=='__main__':
    sheet(sys.argv[1],*map(int,sys.argv[2:]))
