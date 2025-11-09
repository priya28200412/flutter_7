import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  var firebaseAvailable = true;
  try {
    await Firebase.initializeApp();
  } catch (e) {
    // If Firebase isn't configured in this environment, fall back to a local demo store
    firebaseAvailable = false;
    // Optionally print the error for debugging
    // print('Firebase init error: $e');
  }

  runApp(MyApp(firebaseAvailable: firebaseAvailable));
}

class MyApp extends StatelessWidget {
  final bool firebaseAvailable;
  const MyApp({super.key, this.firebaseAvailable = true});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Water Intake Reminder',
      home: WaterReminderScreen(useFirestore: firebaseAvailable),
    );
  }
}

class WaterReminderScreen extends StatefulWidget {
  final bool useFirestore;
  const WaterReminderScreen({super.key, this.useFirestore = true});

  @override
  State<WaterReminderScreen> createState() => _WaterReminderScreenState();
}

class _WaterReminderScreenState extends State<WaterReminderScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _intakeController = TextEditingController();
  // Firestore collection (only initialized if available)
  late final CollectionReference<Map<String, dynamic>> users;

  // Local fallback store used when Firestore isn't available
  final List<Map<String, dynamic>> _localRecords = [];
  final _localController = StreamController<List<Map<String, dynamic>>>.broadcast();

  bool get _useFirestore => widget.useFirestore;

  String _status = "";

  Future<void> _addRecord() async {
    if (_formKey.currentState!.validate()) {
      final intakeVal = int.tryParse(_intakeController.text) ?? 0;
      if (_useFirestore) {
        await users.add({
          'name': _nameController.text,
          'intake': intakeVal,
          'time': DateTime.now().toString(),
        });
      } else {
        // add to local in-memory list and push update
        _localRecords.insert(0, {
          'name': _nameController.text,
          'intake': intakeVal,
          'time': DateTime.now().toString(),
        });
        _localController.add(List.unmodifiable(_localRecords));
      }

      _nameController.clear();
      _intakeController.clear();

      setState(() {
        _status = "Data Saved Successfully!";
      });
    }
  }

  int getTotal(List<QueryDocumentSnapshot<Map<String, dynamic>>> records) {
    var sum = 0;
    for (var doc in records) {
      final value = doc.data()['intake'];
      if (value is int) {
        sum += value;
      } else if (value is double) {
        sum += value.toInt();
      } else if (value is String) {
        sum += int.tryParse(value) ?? 0;
      }
    }
    return sum;
  }

  // helper to get total for local records
  int _getTotalLocal(List<Map<String, dynamic>> records) {
    var sum = 0;
    for (var doc in records) {
      final value = doc['intake'];
      if (value is int) sum += value;
      else if (value is double) sum += value.toInt();
      else if (value is String) sum += int.tryParse(value) ?? 0;
    }
    return sum;
  }

  @override
  void initState() {
    super.initState();
    if (_useFirestore) {
      users = FirebaseFirestore.instance.collection('water_intake');
    } else {
      // Seed some demo local data so UI shows output immediately
      _localRecords.addAll([
        {'name': 'Alice', 'intake': 750, 'time': DateTime.now().toString()},
        {'name': 'Bob', 'intake': 1200, 'time': DateTime.now().toString()},
      ]);
      _localController.add(List.unmodifiable(_localRecords));
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _intakeController.dispose();
    _localController.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: const Text("Water Intake Reminder"),
          backgroundColor: Colors.blueAccent,
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(22),
            child: Container(
              color: _useFirestore ? Colors.green[700] : Colors.orange[700],
              height: 22,
              child: Center(
                child: Text(
                  _useFirestore ? 'Mode: Firestore' : 'Mode: Local (demo)',
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
            ),
          )),
      body: Container(
        padding: const EdgeInsets.all(20),
        child: Column(children: [
          Form(
            key: _formKey,
            child: Column(children: [
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(
                    labelText: "Enter Your Name", border: OutlineInputBorder()),
                validator: (value) =>
                    value == null || value.isEmpty ? "Please enter name!" : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _intakeController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: "Enter water intake (ml)",
                    border: OutlineInputBorder()),
                validator: (value) => value == null || value.isEmpty
                    ? "Please enter water intake!"
                    : null,
              ),
              const SizedBox(height: 10),
              ElevatedButton(
                  onPressed: _addRecord, child: const Text("Save Record")),
              const SizedBox(height: 10),
              Text(_status, style: const TextStyle(color: Colors.green))
            ]),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: _useFirestore
                ? StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: users.snapshots(),
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return Center(child: Text("Error: ${snapshot.error}"));
                      }
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final records = snapshot.data!.docs;
                      if (records.isEmpty) {
                        return const Center(child: Text("No records found"));
                      }

                      final total = getTotal(records);

                      return Column(
                        children: [
                          Expanded(
                            child: ListView.builder(
                              itemCount: records.length,
                              itemBuilder: (context, index) {
                                final rec = records[index];
                                final intakeVal = rec.data()['intake'];
                                final intakeInt = intakeVal is int
                                    ? intakeVal
                                    : (int.tryParse('$intakeVal') ?? 0);
                                return Card(
                                  color: intakeInt < 1000
                                      ? Colors.red[100]
                                      : Colors.blue[50],
                                  child: ListTile(
                                    title: Text(rec.data()['name'] ?? ''),
                                    subtitle: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text("Water Intake: ${intakeInt} ml"),
                                        Text("Time: ${rec.data()['time'] ?? ''}"),
                                        if (intakeInt < 1000)
                                          const Text("⚠️ Low Water Intake!",
                                              style: TextStyle(color: Colors.redAccent))
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(8.0),
                            child: Text("Total Intake: ${total} ml",
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 16)),
                          )
                        ],
                      );
                    })
                : StreamBuilder<List<Map<String, dynamic>>>(
                    stream: _localController.stream,
                    initialData: _localRecords,
                    builder: (context, snapshot) {
                      final records = snapshot.data ?? [];
                      if (records.isEmpty) {
                        return const Center(child: Text("No records found (local)"));
                      }

                      final total = _getTotalLocal(records);

                      return Column(
                        children: [
                          Expanded(
                            child: ListView.builder(
                              itemCount: records.length,
                              itemBuilder: (context, index) {
                                final rec = records[index];
                                final intakeVal = rec['intake'];
                                final intakeInt = intakeVal is int
                                    ? intakeVal
                                    : (int.tryParse('$intakeVal') ?? 0);
                                return Card(
                                  color: intakeInt < 1000
                                      ? Colors.red[100]
                                      : Colors.blue[50],
                                  child: ListTile(
                                    title: Text(rec['name'] ?? ''),
                                    subtitle: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text("Water Intake: ${intakeInt} ml"),
                                        Text("Time: ${rec['time'] ?? ''}"),
                                        if (intakeInt < 1000)
                                          const Text("⚠️ Low Water Intake!",
                                              style: TextStyle(color: Colors.redAccent))
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(8.0),
                            child: Text("Total Intake: ${total} ml",
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 16)),
                          )
                        ],
                      );
                    }),
          ),
        ]),
      ),
    );
  }
}
