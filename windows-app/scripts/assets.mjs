import {mkdir,copyFile,cp} from 'node:fs/promises';
await mkdir('ui/fonts',{recursive:true});
for(const name of ['index.html','style.css']) await copyFile('src/'+name,'ui/'+name);
await cp('../Resources/Fonts','ui/fonts',{recursive:true});
await copyFile('../Resources/AppIconSource.png','ui/icon.png');
