#!/usr/bin/env bash
# Run once, inside the project folder, after lifeos-setup.sh
set -e
[ -f src/store/lifeos.ts ] || { echo "Run lifeos-setup.sh first"; exit 1; }

node <<'JS'
const fs=require('fs');
const sub=(f,a,b)=>{const s=fs.readFileSync(f,'utf8');if(s.includes(b))return;if(!s.includes(a))throw new Error('Patch not found in '+f);fs.writeFileSync(f,s.split(a).join(b));};
sub('src/store/lifeos.ts',".filter(m => m.role !== 'system')","");
sub('src/ai/local.ts',"includesAny(text, ['hello','hi ','hey','good morning','good evening'])","/^(hello|hi|hey|good (morning|evening))\\b[\\s!.,]*$/.test(text)");
sub('src/domain/briefing.ts',"t.completedAt.slice(0,10)","toISODate(new Date(t.completedAt))");
sub('src/domain/briefing.ts',"todayISO, weekDates","todayISO, toISODate, weekDates");
const sig="day: ShiftDay): number | null {\n  if (anchor";
sub('src/domain/shifts.ts',sig,"day: ShiftDay): number | null {\n  if (day.type === 'night') profile = { ...profile, wakeTime:'14:00', bedTime:'08:00' };\n  if (day.type === 'evening') profile = { ...profile, wakeTime:'09:00', bedTime:'02:00' };\n  if (anchor");
JS

cat > src/ui/kit.tsx <<'E'
import type { ReactNode } from 'react';
import { View } from 'react-native';
import { router } from 'expo-router';
import { Chip, GhostButton, Header, Screen } from './components';
export const Page = ({ title, children }: { title: string; children: ReactNode }) => (
  <Screen><Header title={title} right={router.canGoBack() ? <GhostButton label="Close" onPress={() => router.back()} /> : undefined} />{children}</Screen>
);
export const Pick = <T extends string>({ all, value, set }: { all: readonly T[]; value: T; set: (v: T) => void }) => (
  <View style={{ flexDirection:'row', flexWrap:'wrap', gap:8, marginBottom:12 }}>
    {all.map(v => <Chip key={v} label={v} selected={v === value} onPress={() => set(v)} />)}
  </View>
);
E

cat > app/onboarding.tsx <<'E'
import { useState } from 'react';
import { Alert } from 'react-native';
import { router } from 'expo-router';
import { useLifeOS } from '@/store/lifeos';
import { defaultShiftPattern, validateTime } from '@/domain/shifts';
import { PrimaryButton, SwitchRow, TextField } from '@/ui/components';
import { Page, Pick } from '@/ui/kit';
import type { ShiftType } from '@/types';
export default function Onboarding() {
  const create = useLifeOS(s => s.createProfile);
  const [name, setName] = useState(''), [role, setRole] = useState(''), [goal, setGoal] = useState('');
  const [wake, setWake] = useState('07:00'), [bed, setBed] = useState('23:00');
  const [shift, setShift] = useState<ShiftType>('morning'), [consent, setConsent] = useState(false);
  const save = async () => {
    if (!name.trim() || !validateTime(wake) || !validateTime(bed)) return Alert.alert('Check your details', 'Enter a name and times as HH:MM.');
    await create({ name, role, careerGoal: goal, interests: [], wakeTime: wake, bedTime: bed, shiftPattern: defaultShiftPattern(shift), aiContextConsent: consent });
    router.replace('/(tabs)');
  };
  return (<Page title="Welcome to LIFEOS">
    <TextField label="Name" value={name} onChangeText={setName} />
    <TextField label="Role" value={role} onChangeText={setRole} />
    <TextField label="Career goal" value={goal} onChangeText={setGoal} />
    <TextField label="Wake time" value={wake} onChangeText={setWake} />
    <TextField label="Bed time" value={bed} onChangeText={setBed} />
    <Pick all={['morning','evening','night','split','off'] as const} value={shift} set={setShift} />
    <SwitchRow label="Share context with AI" value={consent} onValueChange={setConsent} />
    <PrimaryButton label="Start" onPress={() => void save()} />
  </Page>);
}
E

cat > app/capture.tsx <<'E'
import { useState } from 'react';
import { router } from 'expo-router';
import { useLifeOS } from '@/store/lifeos';
import { PrimaryButton, TextField } from '@/ui/components';
import { Page, Pick } from '@/ui/kit';
export default function Capture() {
  const addTask = useLifeOS(s => s.addTask), addNote = useLifeOS(s => s.addNote);
  const [text, setText] = useState(''), [kind, setKind] = useState<'task'|'idea'|'reference'|'concern'|'question'>('task');
  const save = async () => {
    if (!text.trim()) return;
    if (kind === 'task') await addTask({ title: text }); else await addNote({ title: text, kind });
    router.back();
  };
  return (<Page title="Capture">
    <TextField value={text} onChangeText={setText} autoFocus multiline placeholder="What is on your mind?" />
    <Pick all={['task','idea','reference','concern','question'] as const} value={kind} set={setKind} />
    <PrimaryButton label="Save" onPress={() => void save()} />
  </Page>);
}
E

cat > 'app/task/[id].tsx' <<'E'
import { useState } from 'react';
import { router, useLocalSearchParams } from 'expo-router';
import { useLifeOS } from '@/store/lifeos';
import { GhostButton, PrimaryButton, TextField } from '@/ui/components';
import { Page } from '@/ui/kit';
export default function TaskDetail() {
  const { id } = useLocalSearchParams<{ id: string }>();
  const task = useLifeOS(s => s.tasks.find(t => t.id === id));
  const update = useLifeOS(s => s.updateTask), remove = useLifeOS(s => s.deleteTask);
  const [title, setTitle] = useState(task?.title ?? ''), [notes, setNotes] = useState(task?.notes ?? ''), [due, setDue] = useState(task?.dueDate ?? '');
  if (!task) return <Page title="Task not found">{null}</Page>;
  return (<Page title="Task">
    <TextField label="Title" value={title} onChangeText={setTitle} />
    <TextField label="Notes" value={notes} onChangeText={setNotes} multiline />
    <TextField label="Due (YYYY-MM-DD)" value={due} onChangeText={setDue} />
    <PrimaryButton label="Save" disabled={!title.trim() || (!!due && !/^\d{4}-\d{2}-\d{2}$/.test(due))} onPress={() => void update(task.id, { title: title.trim(), notes, dueDate: due || null }).then(() => router.back())} />
    <GhostButton label="Delete" tone="danger" onPress={() => { router.back(); void remove(task.id); }} />
  </Page>);
}
E

cat > 'app/goal/[id].tsx' <<'E'
import { useState } from 'react';
import { Text, View } from 'react-native';
import { router, useLocalSearchParams } from 'expo-router';
import { useLifeOS } from '@/store/lifeos';
import { Checkbox, GhostButton, PrimaryButton, TextField } from '@/ui/components';
import { Page, Pick } from '@/ui/kit';
import { useTheme } from '@/ui/theme';
export default function GoalDetail() {
  const { id } = useLocalSearchParams<{ id: string }>();
  const s = useLifeOS(), theme = useTheme(), [step, setStep] = useState('');
  const goal = s.goals.find(g => g.id === id);
  if (!goal) return <Page title="Goal not found">{null}</Page>;
  return (<Page title={goal.title}>
    <Pick all={['active','paused','later','completed'] as const} value={goal.status} set={status => void s.updateGoal(goal.id, { status })} />
    <Pick all={['0','25','50','75','100'] as const} value={String(goal.progress) as '0'} set={p => void s.updateGoal(goal.id, { progress: Number(p) })} />
    {s.milestones.filter(m => m.goalId === goal.id).map(m => (
      <View key={m.id} style={{ flexDirection:'row', gap:10, marginBottom:10 }}>
        <Checkbox checked={m.done} onPress={() => void s.toggleMilestone(m.id)} /><Text style={{ color: theme.text }}>{m.title}</Text>
      </View>))}
    <TextField label="New milestone" value={step} onChangeText={setStep} />
    <PrimaryButton label="Add" disabled={!step.trim()} onPress={() => { void s.addMilestone(goal.id, step); setStep(''); }} />
    <GhostButton label="Delete goal" tone="danger" onPress={() => { router.back(); void s.deleteGoal(goal.id); }} />
  </Page>);
}
E

cat > app/routines.tsx <<'E'
import { Text, View } from 'react-native';
import { useLifeOS } from '@/store/lifeos';
import { todayISO } from '@/domain/dates';
import { defaultShiftDay, getShiftForDate, routinesForDate } from '@/domain/shifts';
import { Card, Checkbox } from '@/ui/components';
import { Page, Pick } from '@/ui/kit';
import { useTheme } from '@/ui/theme';
export default function Routines() {
  const s = useLifeOS(), theme = useTheme(), date = todayISO();
  if (!s.profile) return null;
  const day = getShiftForDate(s.profile, date, s.shiftOverrides);
  return (<Page title="Routines">
    <Pick all={['morning','evening','night','split','off'] as const} value={day.type} set={t => void s.setDayShift(date, defaultShiftDay(t))} />
    <Card>{routinesForDate(s.routines, s.profile, s.shiftOverrides, date).map(({ routine, time }) => (
      <View key={routine.id} style={{ flexDirection:'row', gap:10, paddingVertical:8 }}>
        <Checkbox checked={s.routineLogs.some(l => l.routineId === routine.id && l.date === date)} onPress={() => void s.toggleRoutine(routine.id, date)} />
        <Text style={{ color: theme.text }}>{time}  {routine.title}{routine.isMinimum ? ' (minimum)' : ''}</Text>
      </View>))}</Card>
  </Page>);
}
E

cat > app/review.tsx <<'E'
import { useState } from 'react';
import { Text } from 'react-native';
import { useLifeOS } from '@/store/lifeos';
import { Card, PrimaryButton, TextField } from '@/ui/components';
import { Page } from '@/ui/kit';
import { useTheme } from '@/ui/theme';
export default function Review() {
  const save = useLifeOS(s => s.saveReview), reviews = useLifeOS(s => s.reviews), theme = useTheme();
  const [v, setV] = useState(['','','','']);
  const labels = ['Wins','Challenges','Lessons','Next 3 priorities (one per line)'];
  return (<Page title="Weekly review">
    {labels.map((l, i) => <TextField key={l} label={l} multiline value={v[i]} onChangeText={t => setV(v.map((x, j) => j === i ? t : x))} />)}
    <PrimaryButton label="Save review" onPress={() => void save({ wins: v[0], challenges: v[1], lessons: v[2], nextPriorities: v[3].split('\n').filter(x => x.trim()).slice(0,3) }).then(() => setV(['','','','']))} />
    {reviews.map(r => <Card key={r.id}><Text style={{ color: theme.text }}>{r.weekStart}: {r.summary}</Text></Card>)}
  </Page>);
}
E

cat > app/notes.tsx <<'E'
import { Text } from 'react-native';
import { router } from 'expo-router';
import { useLifeOS } from '@/store/lifeos';
import { Card, GhostButton, PrimaryButton } from '@/ui/components';
import { Page } from '@/ui/kit';
import { useTheme } from '@/ui/theme';
export default function Notes() {
  const notes = useLifeOS(s => s.notes), remove = useLifeOS(s => s.deleteNote), theme = useTheme();
  return (<Page title="Notes">
    <PrimaryButton label="Capture a note" onPress={() => router.push('/capture')} />
    {notes.map(n => <Card key={n.id}><Text style={{ color: theme.text }}>{n.title} ({n.kind})</Text><GhostButton label="Delete" tone="danger" onPress={() => void remove(n.id)} /></Card>)}
  </Page>);
}
E

cat > app/settings.tsx <<'E'
import { useState } from 'react';
import { Alert } from 'react-native';
import { router } from 'expo-router';
import { File, Paths } from 'expo-file-system';
import * as Sharing from 'expo-sharing';
import { useLifeOS } from '@/store/lifeos';
import { exportAllData } from '@/db/export';
import { setApiKey } from '@/ai';
import { GhostButton, PrimaryButton, SwitchRow, TextField } from '@/ui/components';
import { Page, Pick } from '@/ui/kit';
export default function Settings() {
  const s = useLifeOS(), p = s.profile;
  const [name, setName] = useState(p?.name ?? ''), [role, setRole] = useState(p?.role ?? ''), [key, setKey] = useState('');
  if (!p) return null;
  const exportData = async () => {
    const f = new File(Paths.cache, 'lifeos-export.json');
    f.create({ overwrite: true }); f.write(JSON.stringify(await exportAllData()));
    await Sharing.shareAsync(f.uri);
  };
  const wipe = () => Alert.alert('Delete everything?', 'This cannot be undone.', [{ text:'Cancel' }, { text:'Delete', style:'destructive', onPress: () => void s.resetAllData().then(() => router.replace('/onboarding')) }]);
  return (<Page title="Settings">
    <TextField label="Name" value={name} onChangeText={setName} />
    <TextField label="Role" value={role} onChangeText={setRole} />
    <PrimaryButton label="Save profile" disabled={!name.trim()} onPress={() => void s.updateProfile({ name, role })} />
    <SwitchRow label="Share context with AI" value={p.aiContextConsent} onValueChange={v => void s.updateProfile({ aiContextConsent: v })} />
    <Pick all={['local','openai'] as const} value={s.settings.aiProvider} set={aiProvider => void s.updateAISettings({ aiProvider })} />
    <TextField label="OpenAI key" value={key} onChangeText={setKey} secureTextEntry />
    <GhostButton label="Save key" onPress={() => { if (key.trim()) void setApiKey(key.trim()).then(() => setKey('')); }} />
    <GhostButton label="Export data" onPress={() => void exportData()} />
    <GhostButton label="Delete all data" tone="danger" onPress={wipe} />
  </Page>);
}
E

cat > app/roadmap.tsx <<'E'
import { Text } from 'react-native';
import { Page } from '@/ui/kit';
import { useTheme } from '@/ui/theme';
export default function Roadmap() {
  const theme = useTheme();
  return <Page title="Roadmap"><Text style={{ color: theme.text, lineHeight:24 }}>Now: Phase 1 core.{'\n'}Next: AI classification and planning.{'\n'}Later: calendar, money, career, learning, backup.</Text></Page>;
}
E
npx expo install babel-preset-expo
echo "Done. Now run: npx tsc --noEmit"
