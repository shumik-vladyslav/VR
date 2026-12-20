
using Godot;


namespace Mandala.menu;


public partial class Menu : CanvasLayer
{
	private Button _dattaButton = default!;
	private Button _mandalaButton = default!;
	private Button _teurgia1Button = default!;
	private Button _teurgia1NewButton = default!;
	private Button _mandala24Button = default!;
	private Button _altarButton = default!;
	private OptionButton _skyOption = default!;
	private OptionButton _qualityOption = default!;
	private Button _exitButton = default!;
	private Button _selectAudioButton = default!;
	private Button _clearPlaylistButton = default!;
	private CheckButton _fullScreen = default!;
	private CheckButton _autoplay = default!;
	private OptionButton _resolutions = default!;
	private Panel _menuLayer = default!;
	private SettingsManager _settingsManager;
	private FileDialog _fileDialog = default!;
	private HBoxContainer _playControl;
	private AudioManager _audioManager = default!;
	private Button _playButton;
	private Button _pauseButton;
	private Button _stopButton;
	private Button _nextButton;
	private Button _mainMenuBtn;

	[Export] public bool IsStartDattaShown { get; set; }
	[Export] public bool IsStartMandalaShown { get; set; }
	[Export] public bool IsStartTeurgia1Shown { get; set; }
	/// Кнопка «Мандала 24 божеств»: по умолчанию видна везде, в самой этой сцене скрыта
	[Export] public bool IsStartMandala24Shown { get; set; } = true;
	/// Кнопка «ВР алтарь»: по умолчанию видна везде, в самой сцене алтаря скрыта
	[Export] public bool IsStartAltarShown { get; set; } = true;

	[Signal]
	public delegate void OpenEventHandler();
	
	[Signal]
	public delegate void CloseEventHandler();
	
	public bool IsOpened => _menuLayer.Visible;
	
	public override void _Ready()
	{
		base._Ready();
		_settingsManager = SettingsManager.GetInstance();
		_menuLayer = GetNode<Panel>("%Panel");
		_dattaButton = GetNode<Button>("%DattaBtn");
		_mandalaButton = GetNode<Button>("%MandalaBtn");
		_teurgia1Button = GetNode<Button>("%Teurgia1Btn");
		_mandala24Button = GetNode<Button>("%Mandala24Btn");
		_mainMenuBtn = GetNode<Button>("%MainMenuBtn");
		
		// в меню только практики и выход: «Датта», «Мандала», музыка и настройки скрыты (узлы оставлены в menu_layer.tscn)
		_dattaButton.Visible = false;
		_mandalaButton.Visible = false;
		_teurgia1Button.Visible = IsStartTeurgia1Shown;
		// вторая кнопка — новая версия практики Теургии 1 (по новому сценарию); первая — старая. Пока спрятана
		_teurgia1NewButton = (Button)_teurgia1Button.Duplicate();
		_teurgia1NewButton.UniqueNameInOwner = false;
		_teurgia1NewButton.Name = "Teurgia1NewBtn";
		_teurgia1NewButton.Text = "Теургия 1 — новая версия";
		_teurgia1NewButton.Visible = false;
		_teurgia1Button.AddSibling(_teurgia1NewButton);
		_mandala24Button.Visible = IsStartMandala24Shown;
		// кнопка ВР-алтаря — копия, под кнопкой мандалы
		_altarButton = (Button)_mandala24Button.Duplicate();
		_altarButton.UniqueNameInOwner = false;
		_altarButton.Name = "AltarBtn";
		_altarButton.Text = "ВР алтарь";
		_altarButton.Visible = IsStartAltarShown;
		_mandala24Button.AddSibling(_altarButton);
		// выбор фона космоса (автозагрузка SpaceSky, src/sky/space_sky.gd) — заголовок как у «Практики» и список
		var skyLabel = (Label)GetNode<Label>("%Panel/Center/Box/VBoxContainer/PracticesLabel").Duplicate();
		skyLabel.Text = "Фон";
		_altarButton.AddSibling(skyLabel);
		_skyOption = new OptionButton();
		_skyOption.Name = "SkyOption";
		skyLabel.AddSibling(_skyOption);
		var spaceSky = GetNodeOrNull("/root/SpaceSky");
		if (spaceSky != null)
		{
			foreach (var name in spaceSky.Call("preset_names").AsStringArray())
				_skyOption.AddItem(name);
			_skyOption.Selected = spaceSky.Get("current").AsInt32();
			_skyOption.ItemSelected += index => spaceSky.Call("set_current", (int)index);
		}
		else
		{
			skyLabel.Visible = false;
			_skyOption.Visible = false;
		}
		// качество графики (автозагрузка GraphicsQuality, src/graphics/graphics_quality.gd) — так же, под выбором фона
		var quality = GetNodeOrNull("/root/GraphicsQuality");
		if (quality != null)
		{
			var qualityLabel = (Label)skyLabel.Duplicate();
			qualityLabel.Text = "Качество графики";
			qualityLabel.Visible = true;
			_skyOption.AddSibling(qualityLabel);
			_qualityOption = new OptionButton();
			_qualityOption.Name = "QualityOption";
			qualityLabel.AddSibling(_qualityOption);
			foreach (var name in quality.Call("preset_names").AsStringArray())
				_qualityOption.AddItem(name);
			_qualityOption.Selected = quality.Get("current").AsInt32();
			_qualityOption.ItemSelected += index => quality.Call("set_current", (int)index);
		}
		_clearPlaylistButton = GetNode<Button>("%ClearPlaylistBtn");
		_selectAudioButton = GetNode<Button>("%SelectAudioBtn");
		_exitButton = GetNode<Button>("%ExitBtn");
		_resolutions = GetNode<OptionButton>("%Resolutions");
		_fullScreen = GetNode<CheckButton>("%FullScreenChb");
		_autoplay = GetNode<CheckButton>("%AutoPlayChb");
		_audioManager = AudioManager.GetInstance();
		_playControl = GetNode<HBoxContainer>("%PlayControl");
		
		_playButton = GetNode<Button>("%Play");
		_pauseButton = GetNode<Button>("%Pause");
		_stopButton = GetNode<Button>("%Stop");
		_nextButton = GetNode<Button>("%Next");
		
		_fileDialog = GetNode<FileDialog>("%FileDialog");
		// Настройка FileDialog
		_fileDialog.Filters = new[] { "*.mp3" }; // Разрешаем только MP3 файлы
		_fileDialog.FilesSelected += OnFilesSelected;
		
		_dattaButton.Pressed += DattaButtonOnPressed;
		_mandalaButton.Pressed += MandalaButtonOnPressed;
		_teurgia1Button.Pressed += Teurgia1ButtonOnPressed;
		_teurgia1NewButton.Pressed += Teurgia1NewButtonOnPressed;
		_mandala24Button.Pressed += Mandala24ButtonOnPressed;
		_altarButton.Pressed += AltarButtonOnPressed;
		_selectAudioButton.Pressed += SelectAudioButtonOnPressed;
		_exitButton.Pressed += ()=> GetTree().Quit();
		_fullScreen.Toggled += FullScreenToggled;
		_autoplay.Toggled += AutoplayOnToggled;
		_clearPlaylistButton.Pressed += ClearPlaylistButtonOnPressed;
		_playButton.Pressed += PlayButtonOnPressed;
		_stopButton.Pressed += StopButtonOnPressed;
		_nextButton.Pressed += NextButtonOnPressed;
		_pauseButton.Pressed += PauseButtonOnPressed;
		LoadStates();
		HidePlayerControls();
		_mainMenuBtn.Pressed += MainMenuBtnOnPressed;
		
		// настройки сохраняются при выходе из игры в SettingsManager._ExitTree
	}

	private void MainMenuBtnOnPressed()
	{
		HideMenu();
		GetTree().ChangeSceneToFile("res://src/app/App.tscn");
	}

	private void PauseButtonOnPressed()
	{
		if (_audioManager.IsPaused)
		{
			return;
		}
		_pauseButton.Disabled = true;
		_playButton.Disabled = false;
		_audioManager.Pause();
	}

	private void NextButtonOnPressed()
	{
		_pauseButton.Disabled = false;
		_playButton.Disabled = true;
		_audioManager.Next();
	}

	private void StopButtonOnPressed()
	{
		_pauseButton.Disabled = true;
		_playButton.Disabled = false;
		_audioManager.Stop();
	}

	private void PlayButtonOnPressed()
	{
		if (_audioManager.IsPaused)
		{
			_audioManager.Resume();
			_pauseButton.Disabled = false;
			_playButton.Disabled = true;
			return;
		}
		_pauseButton.Disabled = false;
		_playButton.Disabled = true;
		_audioManager.Play();
	}

	public void ShowPlayerControls()
	{
		LoadPauseState();
		// кнопки плеера музыки убраны из меню
	}
	
	public void HidePlayerControls()
	{
		_playControl.Visible = false;
	}

	private void ClearPlaylistButtonOnPressed()
	{
		_audioManager.ClearPlayList();
		_audioManager.AddPlayList(new string[]{"res://audio/OmDram.mp3"});
	}

	private void OnFilesSelected(string[] paths)
	{
		_audioManager.AddPlayList(paths);
	}

	private void LoadStates()
	{
		_fullScreen.ButtonPressed = _settingsManager.IsFullScreen;
		_autoplay.ButtonPressed = _settingsManager.IsAutoplay;
		LoadPauseState();
	}

	private void LoadPauseState()
	{
		if (_settingsManager.IsAutoplay)
		{
			_pauseButton.Disabled = false;
			_playButton.Disabled = true;
		}
		else
		{
			_pauseButton.Disabled = true;
			_playButton.Disabled = false;
		}
	}

	private void SelectAudioButtonOnPressed()
	{
		_fileDialog.PopupCentered();
	}

	private void AutoplayOnToggled(bool buttonPressed)
	{
		SettingsManager.GetInstance().IsAutoplay = buttonPressed;
	}

	private void FullScreenToggled(bool buttonPressed)
	{
		SettingsManager.GetInstance().SetFullscreen(buttonPressed);
	}

	private void DattaButtonOnPressed()
	{
		HideMenu();
		OpenScene("res://main.tscn");
	}
	
	private void MandalaButtonOnPressed()
	{
		HideMenu();
		OpenScene("res://mandala5.tscn");
	}

	private void Teurgia1ButtonOnPressed() => OpenTeurgia1(1);

	private void Teurgia1NewButtonOnPressed() => OpenTeurgia1(2);

	/// Версию практики читает practice.gd при запуске сцены (метка "practice_version" у корня дерева)
	private void OpenTeurgia1(int version)
	{
		HideMenu();
		GetTree().Root.SetMeta("practice_version", version);
		OpenScene("res://teurgia1.tscn");
	}

	private void Mandala24ButtonOnPressed()
	{
		HideMenu();
		OpenScene("res://mandala24_3d.tscn");
	}

	private void AltarButtonOnPressed()
	{
		HideMenu();
		OpenScene("res://altar.tscn");
	}

	/// Практики открываются через заставку загрузки (фиолетовый фон и Ом, src/loading/scene_loader.gd):
	/// узел загрузчика живёт в корне дерева, грузит сцену в фоне и тает, когда она уже на экране
	private void OpenScene(string path)
	{
		var root = GetTree().Root;
		root.GetNodeOrNull("SceneLoader")?.Free();
		var loader = (Node)((GDScript)GD.Load("res://src/loading/scene_loader.gd")).New();
		loader.Name = "SceneLoader";
		root.AddChild(loader);
		loader.Call("start", path);
	}

	public override void _ExitTree()
	{
		base._ExitTree();
		_dattaButton.Pressed -= DattaButtonOnPressed;
		_teurgia1Button.Pressed -= Teurgia1ButtonOnPressed;
		_teurgia1NewButton.Pressed -= Teurgia1NewButtonOnPressed;
		_mandala24Button.Pressed -= Mandala24ButtonOnPressed;
		_altarButton.Pressed -= AltarButtonOnPressed;
		_fullScreen.Toggled -= FullScreenToggled;
		_fileDialog.FilesSelected -= OnFilesSelected;
		_selectAudioButton.Pressed -= SelectAudioButtonOnPressed;
		_autoplay.Toggled -= AutoplayOnToggled;
	}

	public void ShowMenu()
	{
		_menuLayer.Visible = true;
		EmitSignal(SignalName.Open);
	}
	public void HideMenu()
	{
		_menuLayer.Visible = false;
		EmitSignal(SignalName.Close);
	}
	
	public void ToggleMenu()
	{
		if (_menuLayer.Visible)
		{
			HideMenu();
		}
		else
		{
			ShowMenu();
		}
	}
}
