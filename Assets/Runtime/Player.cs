using System;
using UnityEngine;

public class Player : MonoBehaviour
{
    // Code from "Beans" Youtube channel
    [SerializeField] private PlayerCharacter playerCharacter;
    [SerializeField] private PlayerCamera playerCamera;
    [SerializeField] private CameraSpring cameraSpring;
    [SerializeField] private CameraLean cameraLean;
    private PlayerInputActions _inputActions;

    // Start is called once before the first execution of Update after the MonoBehaviour is created
    void Start()
    {
        LockCursor();
        _inputActions = new PlayerInputActions();
        _inputActions.Enable();

        playerCharacter.Intialize();
        playerCamera.Initialize(playerCharacter.GetCameraTarget());

        cameraSpring.Initialize();
        cameraLean.Initialize();
    }

    private void OnDestroy()
    {
        _inputActions.Dispose();
    }

    // Update is called once per frame
    void Update()
    {
        var input = _inputActions.Player;
        var deltaTime = Time.deltaTime;

        var cameraInput = new CameraInput
        {
            Look = input.Look.ReadValue<Vector2>(),
        };
        //Get the camera input and update the camera
        var cameraTarget = playerCharacter.GetCameraTarget();
        playerCamera.UpdateRotation(cameraInput);
        playerCamera.UpdatePosition(cameraTarget);
        //Get the character input and update the character
        var characterInput = new CharacterInput
        {
            Rotation = playerCamera.transform.rotation,
            Move = input.Move.ReadValue<Vector2>(),
            Jump = input.Jump.WasPressedThisFrame(),
            JumpSustain = input.Jump.IsPressed(),
            Crouch = input.Crouch.WasPressedThisFrame()
                ? CrouchInput.Toggle
                : CrouchInput.None,
        };
        playerCharacter.UpdateInput(characterInput);
        playerCharacter.UpdateBody(deltaTime);
    }

    private void LateUpdate()
    {
        var deltaTime = Time.deltaTime;
        //Update the camera spring
        var cameraTarget = playerCharacter.GetCameraTarget();
        cameraSpring.UpdateSpring(deltaTime, cameraTarget.up);
        var state = playerCharacter.GetState();
        cameraLean.UpdateLean(deltaTime, state.Acceleration, cameraTarget.up);
    }

    private void LockCursor()
    {
        Cursor.lockState = CursorLockMode.Locked;
        Cursor.visible = false;
    }
}