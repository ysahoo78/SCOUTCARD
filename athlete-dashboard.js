// Display only server-confirmed profile/purchase/card state, never infer payment from a redirect.
export function createAthleteDashboard({review,complete}) {
 const panel=document.createElement('section');panel.id='athlete-dashboard';panel.className='athlete-dashboard wrap setup-only';panel.hidden=true;
 panel.setAttribute('aria-labelledby','dashboard-title');
 panel.innerHTML='<p class="eyebrow">YOUR SCOUTCARD</p><h1 id="dashboard-title" tabindex="-1">Your athlete dashboard</h1><div class="dashboard-statuses"><span id="dashboard-profile-state"></span><span id="dashboard-card-state"></span></div><p id="dashboard-next"></p><div class="dashboard-actions"><button type="button" id="dashboard-review">Review &amp; publish</button><button type="button" id="dashboard-complete">Complete my profile</button><a href="#athlete-workspace">Inbox &amp; cards</a><a href="activate.html" id="dashboard-activate">Activate card</a><a href="family.html">Parent dashboard</a></div>';
 const checklist=document.createElement('ul');checklist.id='profile-checklist';checklist.setAttribute('aria-label','Profile completion checklist');panel.append(checklist);
 document.getElementById('account').before(panel);
 const $=id=>panel.querySelector('#'+id);
 $('dashboard-review').onclick=()=>review();
 $('dashboard-complete').onclick=()=>complete();
 let state={};
 function update(change){
  Object.assign(state,change);panel.hidden=!state.signedIn;
  const published=state.profile?.is_public===true;
  $('dashboard-title').textContent=state.record?.payload?.display_name?state.record.payload.display_name+'’s dashboard':'Your athlete dashboard';
  $('dashboard-profile-state').textContent=published?'Profile published':state.profile?'Profile created · Private':'Loading profile…';
  $('dashboard-card-state').textContent=state.connected?'Card connected':state.purchased===true?'Purchase confirmed':state.connected===false?'Card not connected':'Checking card status…';
  const pendingEdits=published&&state.record&&state.record.published_version!==state.record.version;
  $('dashboard-next').textContent=state.dirty?'Your latest edits are waiting to save. Keep this page open until saving finishes.':!state.record?'Loading your saved information…':published
   ? pendingEdits?'Your public profile is live. Review and publish your latest draft when you want those edits to appear.':state.connected?'You’re ready to share. Open Inbox & cards to find your permanent card link and coach messages.':'Your profile is ready. Have your physical card? Connect it with the private code supplied with it.'
   : 'Your profile is created and private. Complete it whenever you’re ready. To share publicly, add your name and sport, then review and approve publishing. Stats are optional.';
  $('dashboard-complete').disabled=!state.record;
  const data=state.record?.payload||{};
  const items=[['Add display name',!!data.display_name?.trim(),0],['Choose sport',!!data.sport?.trim(),0],['Add stats (optional)',!!data.details?.stats?.trim()||Object.values(data.details?.sport_metrics||{}).some(v=>typeof v==='string'&&!!v.trim()),2],['Add highlights (optional)',!!data.highlight_url?.trim(),3],['Review and approve public sharing',published,4]];
  checklist.replaceChildren();
  for(const [label,done,index] of items){const item=document.createElement('li'),action=document.createElement('button');action.type='button';action.className='secondary';action.textContent=(done?'✓ ':'')+label+(done?'':index===4?': Not published yet':': Not added yet');action.disabled=!state.record;action.onclick=()=>complete(index);item.append(action);checklist.append(item);}
  $('dashboard-review').disabled=!state.record;
  $('dashboard-review').textContent=published?'Review profile updates':'Review & publish';
  $('dashboard-activate').hidden=state.connected===true;
 }
 return {update,reset(){state={};update({signedIn:false});}};
}
