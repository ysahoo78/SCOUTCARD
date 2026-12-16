import {createRequire} from 'node:module';
const {chromium}=createRequire(import.meta.url)('playwright');
const browser=await chromium.launch({headless:true,channel:'chrome'});
try{
 const page=await browser.newPage();
 page.on('dialog',dialog=>dialog.accept());
 const errors=[];page.on('pageerror',error=>errors.push(error.message));
 await page.goto('http://127.0.0.1:4174/onboarding-qa.html');
 await page.locator('#run').click();
 await page.waitForFunction(()=>/COMPLETE:|FAIL /.test(document.querySelector('#results').textContent),null,{timeout:90000});
 const result=await page.locator('#results').innerText();console.log(result);
 if(!result.includes('COMPLETE:')||errors.length){console.log(errors);console.log(await page.frames()[1].evaluate(()=>({controls:[...document.querySelectorAll('.wizard-controls button')].map(b=>({text:b.textContent,hidden:b.hidden,disabled:b.disabled})),status:document.querySelector('#profile-status')?.textContent,calls:window.testState?.calls.slice(-5),db:localStorage.getItem('qa-onboarding-db')})));process.exitCode=1;}
}finally{await browser.close();}
