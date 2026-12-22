import {mkdir,copyFile,cp} from 'node:fs/promises';
await mkdir('ui/fonts',{recursive:true});
for(const name of ['index.html','style.css']) await copyFile('src/'+name,'ui/'+name);
await cp('../Resources/Fonts','ui/fonts',{recursive:true});
await copyFile('src-tauri/icons/icon.png','ui/icon.png');
